const std = @import("std");
const runtime_model = @import("zigdesk-runtime");

pub const ContentSource = runtime_model.ContentSource;
pub const ContentSourceKind = runtime_model.ContentSourceKind;
pub const Runtime = runtime_model.Runtime;
pub const RuntimeConfig = runtime_model.RuntimeConfig;
pub const RuntimeEvent = runtime_model.RuntimeEvent;
pub const RuntimeEventType = runtime_model.RuntimeEventType;
pub const RuntimeEventHandler = runtime_model.RuntimeEventHandler;
pub const RuntimeWindow = runtime_model.RuntimeWindow;
pub const WindowConfig = runtime_model.WindowConfig;
pub const IpcMessage = runtime_model.IpcMessage;
pub const IpcMessageMeta = runtime_model.IpcMessageMeta;
pub const IpcHandler = runtime_model.IpcHandler;
pub const bootstrap = runtime_model.bootstrap;

pub const MockLogKind = enum {
    create_window,
    navigate,
    eval_js,
    emit_to_webview,
    frontend_message,
};

pub const MockLogEntry = struct {
    kind: MockLogKind,
    window_label: ?[]u8 = null,
    webview_label: ?[]u8 = null,
    payload_json: ?[]u8 = null,
    script: ?[]u8 = null,
    content_value: ?[]u8 = null,
    origin: ?[]u8 = null,
    content_kind: ?ContentSourceKind = null,

    pub fn deinit(self: *MockLogEntry, allocator: std.mem.Allocator) void {
        if (self.window_label) |value| allocator.free(value);
        if (self.webview_label) |value| allocator.free(value);
        if (self.payload_json) |value| allocator.free(value);
        if (self.script) |value| allocator.free(value);
        if (self.content_value) |value| allocator.free(value);
        if (self.origin) |value| allocator.free(value);
    }
};

pub const MockWindow = struct {
    allocator: std.mem.Allocator,
    owner: *MockRuntime,
    label_storage: []u8,
    title_storage: []u8,
    webview_label_storage: []u8,
    current_content_source: ?ContentSource = null,
    visible: bool,
    resizable: bool,
    always_on_top: bool,
    eval_scripts: std.ArrayListUnmanaged([]u8) = .empty,
    emitted_messages: std.ArrayListUnmanaged([]u8) = .empty,

    const Self = @This();

    const vtable = RuntimeWindow.VTable{
        .label = label,
        .show = show,
        .hide = hide,
        .focus = focus,
        .minimize = minimize,
        .maximize = maximize,
        .close = close,
        .set_title = setTitle,
        .set_always_on_top = setAlwaysOnTop,
        .navigate = navigate,
        .eval_js = evalJs,
        .emit_to_webview = emitToWebview,
    };

    pub fn init(allocator: std.mem.Allocator, owner: *MockRuntime, config: WindowConfig) !Self {
        var self = Self{
            .allocator = allocator,
            .owner = owner,
            .label_storage = try allocator.dupe(u8, config.label),
            .title_storage = try allocator.dupe(u8, config.title),
            .webview_label_storage = try allocator.dupe(u8, config.webview_label orelse config.label),
            .visible = config.visible,
            .resizable = config.resizable,
            .always_on_top = config.always_on_top,
        };
        errdefer self.deinit();

        if (config.content_source) |source| {
            try self.setOwnedContentSource(source);
        }

        return self;
    }

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.label_storage);
        self.allocator.free(self.title_storage);
        self.allocator.free(self.webview_label_storage);
        if (self.current_content_source) |source| {
            freeOwnedContentSource(self.allocator, source);
        }
        for (self.eval_scripts.items) |item| self.allocator.free(item);
        self.eval_scripts.deinit(self.allocator);
        for (self.emitted_messages.items) |item| self.allocator.free(item);
        self.emitted_messages.deinit(self.allocator);
    }

    pub fn asRuntimeWindow(self: *Self) RuntimeWindow {
        return .{ .ptr = @ptrCast(self), .vtable = &vtable };
    }

    pub fn labelSlice(self: *const Self) []const u8 {
        return self.label_storage;
    }

    pub fn webviewLabel(self: *const Self) []const u8 {
        return self.webview_label_storage;
    }

    pub fn latestEmittedMessage(self: *const Self) ?[]const u8 {
        if (self.emitted_messages.items.len == 0) return null;
        return self.emitted_messages.items[self.emitted_messages.items.len - 1];
    }

    pub fn latestEvalScript(self: *const Self) ?[]const u8 {
        if (self.eval_scripts.items.len == 0) return null;
        return self.eval_scripts.items[self.eval_scripts.items.len - 1];
    }

    fn label(ptr: *anyopaque) []const u8 {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.label_storage;
    }

    fn show(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.visible = true;
    }

    fn hide(ptr: *anyopaque) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.visible = false;
    }

    fn focus(_: *anyopaque) !void {}
    fn minimize(_: *anyopaque) !void {}
    fn maximize(_: *anyopaque) !void {}
    fn close(_: *anyopaque) !void {}

    fn setTitle(ptr: *anyopaque, title: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.allocator.free(self.title_storage);
        self.title_storage = try self.allocator.dupe(u8, title);
    }

    fn setAlwaysOnTop(ptr: *anyopaque, flag: bool) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.always_on_top = flag;
    }

    fn navigate(ptr: *anyopaque, source: ContentSource) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.current_content_source) |current| {
            freeOwnedContentSource(self.allocator, current);
        }
        try self.setOwnedContentSource(source);

        try self.owner.appendLog(.{
            .kind = .navigate,
            .window_label = try self.allocator.dupe(u8, self.label_storage),
            .webview_label = try self.allocator.dupe(u8, self.webview_label_storage),
            .content_value = try self.allocator.dupe(u8, source.value()),
            .content_kind = source.kind(),
        });

        self.owner.dispatchEvent(.{
            .event_type = .webview_navigation_requested,
            .window_label = self.label_storage,
            .webview_label = self.webview_label_storage,
            .payload_json = source.value(),
        });
        self.owner.dispatchEvent(.{
            .event_type = .webview_navigation_committed,
            .window_label = self.label_storage,
            .webview_label = self.webview_label_storage,
            .payload_json = source.value(),
        });
        self.owner.dispatchEvent(.{
            .event_type = .webview_navigation_completed,
            .window_label = self.label_storage,
            .webview_label = self.webview_label_storage,
            .payload_json = source.value(),
        });
    }

    fn evalJs(ptr: *anyopaque, script: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        try self.eval_scripts.append(self.allocator, try self.allocator.dupe(u8, script));
        try self.owner.appendLog(.{
            .kind = .eval_js,
            .window_label = try self.allocator.dupe(u8, self.label_storage),
            .webview_label = try self.allocator.dupe(u8, self.webview_label_storage),
            .script = try self.allocator.dupe(u8, script),
        });
    }

    fn emitToWebview(ptr: *anyopaque, message: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        try self.emitted_messages.append(self.allocator, try self.allocator.dupe(u8, message));
        try self.owner.appendLog(.{
            .kind = .emit_to_webview,
            .window_label = try self.allocator.dupe(u8, self.label_storage),
            .webview_label = try self.allocator.dupe(u8, self.webview_label_storage),
            .payload_json = try self.allocator.dupe(u8, message),
        });
    }

    fn setOwnedContentSource(self: *Self, source: ContentSource) !void {
        self.current_content_source = switch (source) {
            .dev_server => |value| .{ .dev_server = try self.allocator.dupe(u8, value) },
            .bundled_dir => |value| .{ .bundled_dir = try self.allocator.dupe(u8, value) },
        };
    }
};

pub const MockRuntime = struct {
    allocator: std.mem.Allocator,
    config: RuntimeConfig,
    windows: std.ArrayListUnmanaged(*MockWindow) = .empty,
    logs: std.ArrayListUnmanaged(MockLogEntry) = .empty,
    ipc_handler: ?IpcHandler = null,
    event_handler: ?RuntimeEventHandler = null,
    running: bool = false,

    const Self = @This();

    const vtable = Runtime.VTable{
        .create_window = createWindowErased,
        .get_window = getWindowErased,
        .list_window_labels = listWindowLabelsErased,
        .set_ipc_handler = setIpcHandlerErased,
        .set_event_handler = setEventHandlerErased,
        .run = runErased,
        .shutdown = shutdownErased,
        .name = nameErased,
    };

    pub fn init(allocator: std.mem.Allocator, config: RuntimeConfig) Self {
        return .{ .allocator = allocator, .config = config };
    }

    pub fn deinit(self: *Self) void {
        for (self.windows.items) |window_ptr| {
            window_ptr.deinit();
            self.allocator.destroy(window_ptr);
        }
        self.windows.deinit(self.allocator);

        for (self.logs.items) |*entry| entry.deinit(self.allocator);
        self.logs.deinit(self.allocator);
    }

    pub fn asRuntime(self: *Self) Runtime {
        return .{ .ptr = @ptrCast(self), .vtable = &vtable };
    }

    pub fn logCount(self: *const Self) usize {
        return self.logs.items.len;
    }

    pub fn latestLog(self: *const Self) ?*const MockLogEntry {
        if (self.logs.items.len == 0) return null;
        return &self.logs.items[self.logs.items.len - 1];
    }

    pub fn getMockWindow(self: *const Self, label: []const u8) ?*MockWindow {
        for (self.windows.items) |window_ptr| {
            if (std.mem.eql(u8, window_ptr.label_storage, label)) return window_ptr;
        }
        return null;
    }

    pub fn createWindow(self: *Self, config: WindowConfig) !RuntimeWindow {
        if (self.getMockWindow(config.label) != null) {
            return error.WindowAlreadyExists;
        }

        const window_ptr = try self.allocator.create(MockWindow);
        errdefer self.allocator.destroy(window_ptr);

        window_ptr.* = try MockWindow.init(self.allocator, self, config);
        errdefer window_ptr.deinit();

        try self.windows.append(self.allocator, window_ptr);
        try self.appendLog(.{
            .kind = .create_window,
            .window_label = try self.allocator.dupe(u8, window_ptr.label_storage),
            .webview_label = try self.allocator.dupe(u8, window_ptr.webview_label_storage),
        });

        self.dispatchEvent(.{
            .event_type = .window_created,
            .window_label = window_ptr.label_storage,
            .webview_label = window_ptr.webview_label_storage,
        });

        return window_ptr.asRuntimeWindow();
    }

    pub fn getWindow(self: *Self, label: []const u8) ?RuntimeWindow {
        const window_ptr = self.getMockWindow(label) orelse return null;
        return window_ptr.asRuntimeWindow();
    }

    pub fn listWindowLabels(self: *Self, allocator: std.mem.Allocator) ![]const []const u8 {
        const labels = try allocator.alloc([]const u8, self.windows.items.len);
        for (self.windows.items, 0..) |window_ptr, index| {
            labels[index] = window_ptr.label_storage;
        }
        return labels;
    }

    pub fn setIpcHandler(self: *Self, handler: IpcHandler) void {
        self.ipc_handler = handler;
    }

    pub fn setEventHandler(self: *Self, handler: RuntimeEventHandler) void {
        self.event_handler = handler;
    }

    pub fn run(self: *Self) !void {
        self.running = true;
        self.dispatchEvent(.{ .event_type = .runtime_started });
    }

    pub fn shutdown(self: *Self) !void {
        self.running = false;
        self.dispatchEvent(.{ .event_type = .runtime_stopped });
    }

    pub fn simulateFrontendMessage(self: *Self, message: IpcMessage) !void {
        try self.appendLog(.{
            .kind = .frontend_message,
            .window_label = try self.allocator.dupe(u8, message.meta.window_label),
            .webview_label = try self.allocator.dupe(u8, message.meta.webview_label),
            .payload_json = try self.allocator.dupe(u8, message.raw_json),
            .origin = try self.allocator.dupe(u8, message.meta.origin),
        });

        self.dispatchEvent(.{
            .event_type = .ipc_message_received,
            .window_label = message.meta.window_label,
            .webview_label = message.meta.webview_label,
            .payload_json = message.raw_json,
        });

        if (self.ipc_handler) |handler| {
            handler.dispatch(message);
            return;
        }

        return error.NoIpcHandler;
    }

    pub fn simulateFrontendInvoke(self: *Self, meta: IpcMessageMeta, request: bootstrap.BootstrapInvokeRequest) !void {
        const raw_json = try request.toJsonAlloc(self.allocator);
        defer self.allocator.free(raw_json);

        try self.simulateFrontendMessage(.{
            .raw_json = raw_json,
            .meta = meta,
        });
    }

    fn appendLog(self: *Self, entry: MockLogEntry) !void {
        try self.logs.append(self.allocator, entry);
    }

    fn dispatchEvent(self: *Self, event: RuntimeEvent) void {
        if (self.event_handler) |handler| {
            handler.dispatch(event);
        }
    }

    fn createWindowErased(ptr: *anyopaque, config: WindowConfig) anyerror!RuntimeWindow {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.createWindow(config);
    }

    fn getWindowErased(ptr: *anyopaque, label: []const u8) ?RuntimeWindow {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.getWindow(label);
    }

    fn listWindowLabelsErased(ptr: *anyopaque, allocator: std.mem.Allocator) anyerror![]const []const u8 {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.listWindowLabels(allocator);
    }

    fn setIpcHandlerErased(ptr: *anyopaque, handler: IpcHandler) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.setIpcHandler(handler);
    }

    fn setEventHandlerErased(ptr: *anyopaque, handler: RuntimeEventHandler) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.setEventHandler(handler);
    }

    fn runErased(ptr: *anyopaque) anyerror!void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.run();
    }

    fn shutdownErased(ptr: *anyopaque) anyerror!void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.shutdown();
    }

    fn nameErased(_: *anyopaque) []const u8 {
        return "mock-runtime";
    }
};

fn freeOwnedContentSource(allocator: std.mem.Allocator, source: ContentSource) void {
    switch (source) {
        .dev_server => |value| allocator.free(value),
        .bundled_dir => |value| allocator.free(value),
    }
}

test "mock runtime creates windows and records navigation/eval logs" {
    var mock_runtime = MockRuntime.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    const runtime = mock_runtime.asRuntime();
    const window = try runtime.createWindow(.{
        .label = "main",
        .title = "Main",
        .content_source = .{ .dev_server = "http://localhost:5173" },
    });
    try window.navigate(.{ .bundled_dir = "./dist" });
    try window.evalJs("window.ready = true");

    const mock_window = mock_runtime.getMockWindow("main").?;
    try std.testing.expectEqualStrings("main", window.label());
    try std.testing.expectEqualStrings("window.ready = true", mock_window.latestEvalScript().?);
    try std.testing.expect(mock_runtime.logCount() >= 3);
    try std.testing.expect(mock_runtime.latestLog().?.kind == .eval_js);
}

test "mock runtime dispatches ipc messages and runtime events" {
    const Capture = struct {
        ipc_count: usize = 0,
        event_count: usize = 0,

        fn handleIpc(ptr: *anyopaque, _: IpcMessage) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.ipc_count += 1;
        }

        fn handleEvent(ptr: *anyopaque, _: RuntimeEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.event_count += 1;
        }
    };

    var mock_runtime = MockRuntime.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var capture = Capture{};
    mock_runtime.setIpcHandler(.{ .ptr = @ptrCast(&capture), .handle = Capture.handleIpc });
    mock_runtime.setEventHandler(.{ .ptr = @ptrCast(&capture), .handle = Capture.handleEvent });

    const runtime = mock_runtime.asRuntime();
    _ = try runtime.createWindow(.{ .label = "main", .title = "Main" });
    try runtime.run();

    try mock_runtime.simulateFrontendMessage(.{
        .raw_json = "{\"kind\":\"invoke\",\"id\":\"req_01\"}",
        .meta = .{
            .window_label = "main",
            .webview_label = "main",
            .origin = "app://local",
            .request_id = "req_01",
        },
    });

    try std.testing.expectEqual(@as(usize, 1), capture.ipc_count);
    try std.testing.expect(capture.event_count >= 2);
    try std.testing.expect(mock_runtime.latestLog().?.kind == .frontend_message);
}

test "mock runtime supports minimal js native js roundtrip" {
    const EchoBridge = struct {
        runtime: *MockRuntime,

        fn handle(ptr: *anyopaque, message: IpcMessage) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            var parsed = std.json.parseFromSlice(bootstrap.BootstrapInvokeRequest, self.runtime.allocator, message.raw_json, .{}) catch return;
            defer parsed.deinit();

            const request = parsed.value;
            const response = bootstrap.BootstrapResponseEnvelope{
                .id = request.id,
                .ok = true,
                .data_json = "{\"pong\":true}",
            };

            const response_json = response.toJsonAlloc(self.runtime.allocator) catch return;
            defer self.runtime.allocator.free(response_json);

            const window = self.runtime.getWindow(message.meta.window_label) orelse return;
            window.emitToWebview(response_json) catch return;
        }
    };

    var mock_runtime = MockRuntime.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    const runtime = mock_runtime.asRuntime();
    _ = try runtime.createWindow(.{ .label = "main", .title = "Main" });

    var bridge = EchoBridge{ .runtime = &mock_runtime };
    runtime.setIpcHandler(.{ .ptr = @ptrCast(&bridge), .handle = EchoBridge.handle });

    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_01",
    }, .{
        .id = "req_01",
        .command = "app.getMetadata",
        .payload_json = "{}",
    });

    const window = mock_runtime.getMockWindow("main").?;
    const latest_message = window.latestEmittedMessage().?;

    try std.testing.expect(std.mem.indexOf(u8, latest_message, "\"kind\":\"response\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, latest_message, "\"id\":\"req_01\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, latest_message, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, latest_message, "pong") != null);
}
