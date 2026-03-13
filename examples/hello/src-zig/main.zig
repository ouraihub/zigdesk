const std = @import("std");
const hello_smoke_options = @import("hello_smoke_options");
const core = @import("zigdesk-core");
const runtime_model = @import("zigdesk-runtime");
const runtime_native = @import("zigdesk-runtime-native");
const plugins = @import("zigdesk-plugins");

const dev_index_html = @embedFile("dev-smoke-index.html");
const dev_main_js = @embedFile("dev-smoke-main.js");
const hello_dev_origin = "http://127.0.0.1:43110/?smoke=1";

const dev_server_script =
    \\param([string]$Prefix, [string]$Root, [string]$ReadyFile, [string]$Mode)
    \\$listener = New-Object System.Net.HttpListener
    \\$listener.Prefixes.Add($Prefix)
    \\$listener.Start()
    \\[System.IO.File]::WriteAllText($ReadyFile, 'ready')
    \\try {
    \\  while ($listener.IsListening) {
    \\    try {
    \\      $context = $listener.GetContext()
    \\    } catch {
    \\      break
    \\    }
    \\
    \\    if ($Mode -eq '404') {
    \\      $body = [System.Text.Encoding]::UTF8.GetBytes('not found')
    \\      $context.Response.StatusCode = 404
    \\      $context.Response.ContentType = 'text/plain; charset=utf-8'
    \\      $context.Response.OutputStream.Write($body, 0, $body.Length)
    \\      $context.Response.Close()
    \\      continue
    \\    }
    \\
    \\    $path = $context.Request.Url.AbsolutePath
    \\    if ([string]::IsNullOrEmpty($path) -or $path -eq '/') {
    \\      $path = '/index.html'
    \\    }
    \\
    \\    $relative = [System.Uri]::UnescapeDataString($path.TrimStart('/'))
    \\    $filePath = Join-Path $Root $relative
    \\
    \\    if (Test-Path $filePath -PathType Leaf) {
    \\      $bytes = [System.IO.File]::ReadAllBytes($filePath)
    \\      switch ([System.IO.Path]::GetExtension($filePath).ToLowerInvariant()) {
    \\        '.html' { $context.Response.ContentType = 'text/html; charset=utf-8' }
    \\        '.js' { $context.Response.ContentType = 'text/javascript; charset=utf-8' }
    \\        default { $context.Response.ContentType = 'application/octet-stream' }
    \\      }
    \\      $context.Response.StatusCode = 200
    \\      $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    \\    } else {
    \\      $body = [System.Text.Encoding]::UTF8.GetBytes('not found')
    \\      $context.Response.StatusCode = 404
    \\      $context.Response.ContentType = 'text/plain; charset=utf-8'
    \\      $context.Response.OutputStream.Write($body, 0, $body.Length)
    \\    }
    \\
    \\    $context.Response.Close()
    \\  }
    \\} finally {
    \\  if ($listener.IsListening) {
    \\    $listener.Stop()
    \\  }
    \\  $listener.Close()
    \\}
;

const SmokeScenario = enum {
    success,
    no_server,
    http_404,
    no_protocol,

    fn fromBuildOptions() SmokeScenario {
        if (hello_smoke_options.simulate_no_server) return .no_server;
        if (hello_smoke_options.simulate_http_404) return .http_404;
        if (hello_smoke_options.simulate_no_protocol) return .no_protocol;
        return .success;
    }

    fn asText(self: SmokeScenario) []const u8 {
        return switch (self) {
            .success => "success",
            .no_server => "no_server",
            .http_404 => "http_404",
            .no_protocol => "no_protocol",
        };
    }
};

const SmokeOutcome = enum(u8) {
    pending = 0,
    completed = 1,
    failed = 2,
    timed_out = 3,
};

const HelloDevServer = struct {
    allocator: std.mem.Allocator,
    root_path: []u8,
    script_path: []u8,
    ready_file_path: []u8,
    dev_url: []u8,
    mode_text: []const u8,
    child: ?std.process.Child = null,

    fn start(allocator: std.mem.Allocator, scenario: SmokeScenario) !HelloDevServer {
        const root_relative = try std.fs.path.join(allocator, &.{ "target", "zigdesk", "hello-dev-smoke" });
        defer allocator.free(root_relative);
        try std.fs.cwd().makePath(root_relative);

        const root_path = try std.fs.cwd().realpathAlloc(allocator, root_relative);
        errdefer allocator.free(root_path);

        const script_path = try std.fs.path.join(allocator, &.{ root_path, "server.ps1" });
        errdefer allocator.free(script_path);
        const ready_file_path = try std.fs.path.join(allocator, &.{ root_path, "ready.txt" });
        errdefer allocator.free(ready_file_path);
        const dev_url = try allocator.dupe(u8, "http://127.0.0.1:43110/?smoke=1");
        errdefer allocator.free(dev_url);

        var server = HelloDevServer{
            .allocator = allocator,
            .root_path = root_path,
            .script_path = script_path,
            .ready_file_path = ready_file_path,
            .dev_url = dev_url,
            .mode_text = if (scenario == .http_404) "404" else "ok",
        };
        errdefer server.deinit();

        try server.writeAssets();
        try server.spawnProcess();
        try server.waitUntilReady(5000);
        return server;
    }

    fn deinit(self: *HelloDevServer) void {
        if (self.child) |*child| {
            _ = child.kill() catch {};
            _ = child.wait() catch {};
        }
        self.allocator.free(self.dev_url);
        self.allocator.free(self.ready_file_path);
        self.allocator.free(self.script_path);
        self.allocator.free(self.root_path);
    }

    fn writeAssets(self: *HelloDevServer) !void {
        var root_dir = try std.fs.openDirAbsolute(self.root_path, .{});
        defer root_dir.close();

        root_dir.deleteFile("ready.txt") catch {};
        try root_dir.writeFile(.{ .sub_path = "index.html", .data = dev_index_html });
        try root_dir.writeFile(.{ .sub_path = "main.js", .data = dev_main_js });
        try root_dir.writeFile(.{ .sub_path = "server.ps1", .data = dev_server_script });
    }

    fn spawnProcess(self: *HelloDevServer) !void {
        var child = std.process.Child.init(&.{
            "powershell.exe",
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            self.script_path,
            "-Prefix",
            "http://127.0.0.1:43110/",
            "-Root",
            self.root_path,
            "-ReadyFile",
            self.ready_file_path,
            "-Mode",
            self.mode_text,
        }, self.allocator);
        child.stdin_behavior = .Ignore;
        child.stdout_behavior = .Ignore;
        child.stderr_behavior = .Inherit;
        try child.spawn();
        self.child = child;
    }

    fn waitUntilReady(self: *HelloDevServer, timeout_ms: u64) !void {
        var waited_ms: u64 = 0;
        while (waited_ms < timeout_ms) : (waited_ms += 50) {
            if (fileExists(self.ready_file_path)) return;
            std.Thread.sleep(50 * std.time.ns_per_ms);
        }
        return error.DevServerStartTimedOut;
    }
};

const SmokeHarness = struct {
    allocator: std.mem.Allocator,
    runtime: *runtime_native.WindowsRuntime,
    keep_open: bool,
    scenario: SmokeScenario,
    status: std.atomic.Value(u8) = std.atomic.Value(u8).init(@intFromEnum(SmokeOutcome.pending)),
    internal_done_count: usize = 0,
    navigation_completed_count: usize = 0,
    ipc_event_count: usize = 0,
    last_payload: ?[]u8 = null,

    fn deinit(self: *@This()) void {
        if (self.last_payload) |value| self.allocator.free(value);
    }

    fn outcome(self: *const @This()) SmokeOutcome {
        return @enumFromInt(self.status.load(.seq_cst));
    }

    fn setOutcome(self: *@This(), outcome_value: SmokeOutcome) void {
        self.status.store(@intFromEnum(outcome_value), .seq_cst);
    }

    fn setLastPayload(self: *@This(), payload_json: ?[]const u8) void {
        if (self.last_payload) |value| {
            self.allocator.free(value);
            self.last_payload = null;
        }
        if (payload_json) |payload| {
            self.last_payload = self.allocator.dupe(u8, payload) catch null;
        }
    }

    fn handleInternalEvent(ptr: *anyopaque, event_value: core.InternalEvent) void {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        self.setLastPayload(event_value.payload_json);

        if (std.mem.eql(u8, event_value.name, "hello.dev-smoke.done")) {
            self.internal_done_count += 1;
            self.setOutcome(.completed);
            std.debug.print("[hello dev smoke] event {s} {s}\n", .{ event_value.name, event_value.payload_json orelse "{}" });
            if (!self.keep_open) {
                self.runtime.shutdown() catch {};
            }
            return;
        }

        if (std.mem.eql(u8, event_value.name, "hello.dev-smoke.failed")) {
            self.setOutcome(.failed);
            std.debug.print("[hello dev smoke] event {s} {s}\n", .{ event_value.name, event_value.payload_json orelse "{}" });
            self.runtime.shutdown() catch {};
        }
    }

    fn handleRuntimeEvent(ptr: *anyopaque, event_value: runtime_model.RuntimeEvent) void {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        switch (event_value.event_type) {
            .webview_navigation_completed => {
                self.navigation_completed_count += 1;
                self.setLastPayload(event_value.payload_json);
                std.debug.print("[hello dev smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
                if (self.scenario == .http_404 or self.scenario == .no_server) {
                    if (event_value.payload_json) |payload_json| {
                        if (std.mem.indexOf(u8, payload_json, "\"navigationSuccess\":false") != null) {
                            self.setOutcome(.failed);
                            self.runtime.shutdown() catch {};
                        }
                    }
                }
            },
            .ipc_message_received => {
                self.ipc_event_count += 1;
                self.setLastPayload(event_value.payload_json);
                std.debug.print("[hello dev smoke] event {s} {s}\n", .{ event_value.event_type.asText(), event_value.payload_json orelse "{}" });
            },
            else => {},
        }
    }
};

const RuntimeWatchdog = struct {
    thread: std.Thread,

    fn start(runtime: *runtime_native.WindowsRuntime, status: *std.atomic.Value(u8), timeout_ms: u64) !RuntimeWatchdog {
        return .{ .thread = try std.Thread.spawn(.{}, workerMain, .{ runtime, status, timeout_ms }) };
    }

    fn join(self: *RuntimeWatchdog) void {
        self.thread.join();
    }

    fn workerMain(runtime: *runtime_native.WindowsRuntime, status: *std.atomic.Value(u8), timeout_ms: u64) void {
        var waited_ms: u64 = 0;
        while (waited_ms < timeout_ms) : (waited_ms += 50) {
            if (status.load(.seq_cst) != @intFromEnum(SmokeOutcome.pending)) return;
            std.Thread.sleep(50 * std.time.ns_per_ms);
        }

        if (status.load(.seq_cst) == @intFromEnum(SmokeOutcome.pending)) {
            status.store(@intFromEnum(SmokeOutcome.timed_out), .seq_cst);
            runtime.shutdown() catch {};
        }
    }
};

fn fileExists(path: []const u8) bool {
    std.fs.accessAbsolute(path, .{}) catch return false;
    return true;
}

fn setupHelloApp(
    allocator: std.mem.Allocator,
    runtime: *runtime_native.WindowsRuntime,
    dev_url: []const u8,
) !core.App {
    var builder = core.AppBuilder.init(allocator);
    errdefer builder.deinit();

    const capability_origins = &.{hello_dev_origin};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Hello Example",
            .identifier = "com.example.hello",
            .version = "0.1.0",
            .build = .{
                .frontendDist = "./dist",
                .devUrl = "http://localhost:5173",
            },
            .app = .{
                .windows = &.{.{
                    .label = "main",
                    .title = "Hello Example",
                    .width = 960,
                    .height = 640,
                    .resizable = true,
                    .visible = true,
                }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(runtime.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = capability_origins,
        .permissions = &.{ "app.default", "window.default", "event.default" },
    }}).withPermissions(&.{
        .{ .identifier = "app.default", .commands = .{ .allow = &.{ "app.getMetadata", "app.getVersion", "app.getIdentifier", "app.getPaths" } } },
        .{ .identifier = "window.default", .commands = .{ .allow = &.{ "window.show", "window.hide", "window.focus", "window.minimize", "window.maximize", "window.getCurrent", "window.list" } } },
        .{ .identifier = "event.default", .commands = .{ .allow = &.{ "event.emit", "event.emitTo", "event.listen", "event.once", "event.unlisten" } } },
    }).withDevUrlOverride(dev_url);

    _ = try builder.withPlugin(plugins.createAppPlugin());
    _ = try builder.withPlugin(plugins.createWindowPlugin());
    _ = try builder.withPlugin(plugins.createEventPlugin());

    const app_value = try builder.build();
    builder.deinit();
    return app_value;
}

fn runNoProtocolScenario(runtime: *runtime_native.WindowsRuntime, harness: *SmokeHarness, dev_url: []const u8) !void {
    const runtime_value = runtime.asRuntime();
    runtime_value.setEventHandler(.{ .ptr = @ptrCast(harness), .handle = SmokeHarness.handleRuntimeEvent });
    _ = try runtime_value.createWindow(.{
        .label = "main",
        .title = "Hello Example",
        .width = 960,
        .height = 640,
        .resizable = true,
        .visible = true,
        .content_source = .{ .dev_server = dev_url },
    });

    var watchdog = try RuntimeWatchdog.start(runtime, &harness.status, 4000);
    defer watchdog.join();
    try runtime_value.run();
}

fn printDiagnostics(runtime: *runtime_native.WindowsRuntime, harness: *SmokeHarness) void {
    const native_window = runtime.getWindowsWindow("main") orelse return;
    std.debug.print("[hello dev smoke] resolved_target={s}\n", .{native_window.resolved_content_target orelse "<none>"});
    std.debug.print(
        "[hello dev smoke] navigation requested={d} committed={d} completed={d} success={any} nav_id={any} web_error={any}\n",
        .{
            native_window.navigation_diagnostics.request_count,
            native_window.navigation_diagnostics.commit_count,
            native_window.navigation_diagnostics.completed_count,
            native_window.navigation_diagnostics.last_completed_success,
            native_window.navigation_diagnostics.last_navigation_id,
            native_window.navigation_diagnostics.last_web_error_status,
        },
    );
    std.debug.print(
        "[hello dev smoke] bridge_ready={} bootstrap_registered={} ipc_events={d} outcome={s}\n",
        .{
            native_window.bridge_ready,
            native_window.bootstrap_script_registration_success,
            harness.ipc_event_count,
            @tagName(harness.outcome()),
        },
    );
}

fn assertScenarioOutcome(runtime: *runtime_native.WindowsRuntime, harness: *SmokeHarness) !void {
    const native_window = runtime.getWindowsWindow("main") orelse return error.WindowNotFound;
    switch (harness.scenario) {
        .success => {
            if (harness.outcome() != .completed) return error.HelloDevSmokeFailed;
            const payload_json = harness.last_payload orelse return error.ExpectedSmokePayloadNotObserved;
            if (std.mem.indexOf(u8, payload_json, "\"diagnostics\"") == null) return error.ExpectedDiagnosticsPayloadNotObserved;
            if (std.mem.indexOf(u8, payload_json, "bootstrap.host_dispatch_installed") == null) return error.ExpectedBootstrapDiagnosticNotObserved;
            if (std.mem.indexOf(u8, payload_json, "host.event_received") == null) return error.ExpectedHostEventDiagnosticNotObserved;
        },
        .no_server, .http_404 => {
            if (native_window.navigation_diagnostics.last_completed_success != null and !native_window.navigation_diagnostics.last_completed_success.?) return;
            return error.ExpectedNavigationFailureNotObserved;
        },
        .no_protocol => {
            if (harness.outcome() != .timed_out) return error.ExpectedProtocolTimeoutNotObserved;
            if (native_window.navigation_diagnostics.last_completed_success == null or !native_window.navigation_diagnostics.last_completed_success.?) {
                return error.ExpectedNavigationSuccessBeforeProtocolTimeout;
            }
            if (harness.ipc_event_count == 0) return error.ExpectedIpcMessageNotObserved;
        },
    }
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();
    const scenario = SmokeScenario.fromBuildOptions();

    var runtime = runtime_native.WindowsRuntime.init(allocator, .{});
    defer runtime.deinit();

    if (runtime.create_environment_proc == null) {
        std.debug.print("[hello dev smoke] WebView2 environment entry unavailable (backend={s})\n", .{runtime.backendName()});
        return error.WebView2Unavailable;
    }

    var dev_url_storage: ?[]u8 = null;
    defer if (dev_url_storage) |value| allocator.free(value);
    var dev_server: ?HelloDevServer = null;
    defer if (dev_server) |*server| server.deinit();

    if (scenario != .no_server) {
        dev_server = try HelloDevServer.start(allocator, scenario);
    } else {
        dev_url_storage = try allocator.dupe(u8, "http://127.0.0.1:43110/?smoke=1");
    }

    const dev_url = if (dev_server) |*server| server.dev_url else dev_url_storage.?;

    std.debug.print("[hello dev smoke] backend={s}\n", .{runtime.backendName()});
    std.debug.print("[hello dev smoke] scenario={s}\n", .{scenario.asText()});
    std.debug.print("[hello dev smoke] devUrl={s}\n", .{dev_url});

    var harness = SmokeHarness{
        .allocator = allocator,
        .runtime = &runtime,
        .keep_open = hello_smoke_options.keep_open,
        .scenario = scenario,
    };
    defer harness.deinit();

    switch (scenario) {
        .success, .http_404, .no_server => {
            var app = try setupHelloApp(allocator, &runtime, dev_url);
            defer app.deinit();
            try app.event_bus.addInternalListener(.{ .ptr = @ptrCast(&harness), .call = SmokeHarness.handleInternalEvent });
            var watchdog = try RuntimeWatchdog.start(&runtime, &harness.status, 4000);
            defer watchdog.join();
            try app.run();
        },
        .no_protocol => {
            try runNoProtocolScenario(&runtime, &harness, dev_url);
        },
    }

    printDiagnostics(&runtime, &harness);
    try assertScenarioOutcome(&runtime, &harness);
}
