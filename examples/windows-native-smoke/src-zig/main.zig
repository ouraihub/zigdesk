const std = @import("std");
const smoke_options = @import("smoke_options");
const runtime_model = @import("zigdesk-runtime");
const runtime_native = @import("zigdesk-runtime-native");

const bootstrap = runtime_model.bootstrap;

const SmokeHarness = struct {
    allocator: std.mem.Allocator,
    runtime: *runtime_native.WindowsRuntime,
    keep_open: bool = false,
    invoke_count: usize = 0,
    roundtrip_ok: bool = false,
    navigation_requested_count: usize = 0,
    navigation_committed_count: usize = 0,
    navigation_completed_count: usize = 0,
    ipc_event_count: usize = 0,
    last_event_payload: ?[]u8 = null,

    fn deinit(self: *@This()) void {
        if (self.last_event_payload) |value| self.allocator.free(value);
    }

    fn setLastEventPayload(self: *@This(), payload_json: ?[]const u8) void {
        if (self.last_event_payload) |value| {
            self.allocator.free(value);
            self.last_event_payload = null;
        }
        if (payload_json) |payload| {
            self.last_event_payload = self.allocator.dupe(u8, payload) catch null;
        }
    }

    fn handle(ptr: *anyopaque, message: runtime_model.IpcMessage) void {
        const self: *@This() = @ptrCast(@alignCast(ptr));

        if (std.json.parseFromSlice(bootstrap.BootstrapInvokeRequest, self.allocator, message.raw_json, .{})) |parsed| {
            defer parsed.deinit();
            const request = parsed.value;
            if (std.mem.eql(u8, request.command, "windowsNativeSmoke.ping")) {
                self.invoke_count += 1;
                std.debug.print("[zigdesk smoke] invoke {s} from {s}\n", .{ request.command, message.meta.origin });

                const response = bootstrap.BootstrapResponseEnvelope{
                    .id = request.id,
                    .ok = true,
                    .data_json = "{\"pong\":true,\"source\":\"windows-runtime\"}",
                };
                const response_json = response.toJsonAlloc(self.allocator) catch return;
                defer self.allocator.free(response_json);

                const window = self.runtime.getWindow(message.meta.window_label) orelse return;
                window.emitToWebview(response_json) catch return;
                return;
            }
        } else |_| {}

        if (std.json.parseFromSlice(bootstrap.BootstrapEventRequest, self.allocator, message.raw_json, .{})) |parsed_event| {
            defer parsed_event.deinit();
            const request = parsed_event.value;
            if (std.mem.eql(u8, request.name, "windows-native-smoke.done")) {
                self.setLastEventPayload(request.payload_json);
                self.roundtrip_ok = true;
                std.debug.print("[zigdesk smoke] roundtrip completed\n", .{});
                if (!self.keep_open) {
                    self.runtime.shutdown() catch {};
                }
            }
        } else |_| {}
    }

    fn handleEvent(ptr: *anyopaque, event_value: runtime_model.RuntimeEvent) void {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        switch (event_value.event_type) {
            .webview_navigation_requested => {
                self.navigation_requested_count += 1;
                std.debug.print("[zigdesk smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
            },
            .webview_navigation_committed => {
                self.navigation_committed_count += 1;
                std.debug.print("[zigdesk smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
            },
            .webview_navigation_completed => {
                self.navigation_completed_count += 1;
                std.debug.print("[zigdesk smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
            },
            .ipc_message_received => {
                self.ipc_event_count += 1;
                std.debug.print("[zigdesk smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
            },
            else => {},
        }
    }
};

fn envFlagEnabled(allocator: std.mem.Allocator, name: []const u8) bool {
    const value = std.process.getEnvVarOwned(allocator, name) catch return false;
    defer allocator.free(value);

    return std.ascii.eqlIgnoreCase(value, "1") or
        std.ascii.eqlIgnoreCase(value, "true") or
        std.ascii.eqlIgnoreCase(value, "yes") or
        std.ascii.eqlIgnoreCase(value, "on");
}

fn argsContainKeepOpen(allocator: std.mem.Allocator) !bool {
    var args = try std.process.argsWithAllocator(allocator);
    defer args.deinit();

    _ = args.next();
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--keep-open")) return true;
    }
    return false;
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();
    const keep_open = smoke_options.keep_open or envFlagEnabled(allocator, "ZIGDESK_SMOKE_KEEP_OPEN") or try argsContainKeepOpen(allocator);

    var runtime = runtime_native.WindowsRuntime.init(allocator, .{});
    defer runtime.deinit();

    if (runtime.create_environment_proc == null) {
        std.debug.print("[zigdesk smoke] WebView2 environment entry unavailable (backend={s})\n", .{runtime.backendName()});
        return error.WebView2Unavailable;
    }

    const runtime_value = runtime.asRuntime();
    var harness = SmokeHarness{ .allocator = allocator, .runtime = &runtime, .keep_open = keep_open };
    defer harness.deinit();
    runtime_value.setIpcHandler(.{ .ptr = @ptrCast(&harness), .handle = SmokeHarness.handle });
    runtime_value.setEventHandler(.{ .ptr = @ptrCast(&harness), .handle = SmokeHarness.handleEvent });

    std.debug.print("[zigdesk smoke] backend={s}\n", .{runtime.backendName()});
    _ = try runtime_value.createWindow(.{
        .label = "main",
        .title = "Windows Native Smoke",
        .content_source = .{ .bundled_dir = "examples/windows-native-smoke/dist" },
    });
    const native_window = runtime.getWindowsWindow("main").?;
    std.debug.print(
        "[zigdesk smoke] state env_attached={} controller_attached={} webview_ready={} settings_applied={} bootstrap_registered={} bridge_ready={} setup_stage={s} setup_hr={any}\n",
        .{
            native_window.environment_attached,
            native_window.controller_attached,
            native_window.webview_ready,
            native_window.settings_applied,
            native_window.bootstrap_script_registration_success,
            native_window.bridge_ready,
            native_window.last_setup_stage.asText(),
            native_window.last_setup_hresult,
        },
    );
    std.debug.print("[zigdesk smoke] resolved_target={s}\n", .{native_window.resolved_content_target orelse "<none>"});

    if (keep_open) {
        std.debug.print("[zigdesk smoke] preview mode enabled, close the window manually after观察\n", .{});
    }

    try runtime_value.run();

    std.debug.print(
        "[zigdesk smoke] diagnostics nav_requested={d} nav_committed={d} nav_completed={d} ipc_events={d}\n",
        .{
            harness.navigation_requested_count,
            harness.navigation_committed_count,
            harness.navigation_completed_count,
            harness.ipc_event_count,
        },
    );

    if (!harness.roundtrip_ok or harness.invoke_count == 0) {
        return error.SmokeRoundtripFailed;
    }

    const payload_json = harness.last_event_payload orelse return error.ExpectedSmokePayloadNotObserved;
    if (std.mem.indexOf(u8, payload_json, "\"diagnostics\"") == null) return error.ExpectedDiagnosticsPayloadNotObserved;
    if (std.mem.indexOf(u8, payload_json, "bootstrap.host_dispatch_installed") == null) return error.ExpectedBootstrapDiagnosticNotObserved;
    if (std.mem.indexOf(u8, payload_json, "host.response_received") == null) return error.ExpectedHostResponseDiagnosticNotObserved;
}
