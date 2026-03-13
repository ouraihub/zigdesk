const std = @import("std");
const window_model = @import("window.zig");
const events_model = @import("events.zig");

pub const RuntimeWindow = window_model.RuntimeWindow;
pub const WindowConfig = window_model.WindowConfig;
pub const RuntimeEvent = events_model.RuntimeEvent;
pub const RuntimeEventHandler = events_model.RuntimeEventHandler;

pub const RuntimeConfig = struct {
    app_id: ?[]const u8 = null,
    enable_devtools: bool = false,
};

pub const IpcMessageMeta = struct {
    window_label: []const u8,
    webview_label: []const u8,
    origin: []const u8,
    request_id: ?[]const u8 = null,
};

pub const IpcMessage = struct {
    raw_json: []const u8,
    meta: IpcMessageMeta,
};

pub const IpcHandler = struct {
    ptr: *anyopaque,
    handle: *const fn (ptr: *anyopaque, message: IpcMessage) void,

    pub fn dispatch(self: IpcHandler, message: IpcMessage) void {
        self.handle(self.ptr, message);
    }
};

pub const Runtime = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        create_window: *const fn (ptr: *anyopaque, config: WindowConfig) anyerror!RuntimeWindow,
        get_window: *const fn (ptr: *anyopaque, label: []const u8) ?RuntimeWindow,
        list_window_labels: *const fn (ptr: *anyopaque, allocator: std.mem.Allocator) anyerror![]const []const u8,
        set_ipc_handler: *const fn (ptr: *anyopaque, handler: IpcHandler) void,
        set_event_handler: *const fn (ptr: *anyopaque, handler: RuntimeEventHandler) void,
        run: *const fn (ptr: *anyopaque) anyerror!void,
        shutdown: *const fn (ptr: *anyopaque) anyerror!void,
        name: *const fn (ptr: *anyopaque) []const u8,
    };

    pub fn createWindow(self: Runtime, config: WindowConfig) !RuntimeWindow {
        return self.vtable.create_window(self.ptr, config);
    }

    pub fn getWindow(self: Runtime, label: []const u8) ?RuntimeWindow {
        return self.vtable.get_window(self.ptr, label);
    }

    pub fn listWindowLabels(self: Runtime, allocator: std.mem.Allocator) ![]const []const u8 {
        return self.vtable.list_window_labels(self.ptr, allocator);
    }

    pub fn setIpcHandler(self: Runtime, handler: IpcHandler) void {
        self.vtable.set_ipc_handler(self.ptr, handler);
    }

    pub fn setEventHandler(self: Runtime, handler: RuntimeEventHandler) void {
        self.vtable.set_event_handler(self.ptr, handler);
    }

    pub fn run(self: Runtime) !void {
        return self.vtable.run(self.ptr);
    }

    pub fn shutdown(self: Runtime) !void {
        return self.vtable.shutdown(self.ptr);
    }

    pub fn name(self: Runtime) []const u8 {
        return self.vtable.name(self.ptr);
    }
};

test "runtime wrapper delegates to vtable and handlers" {
    const DummyWindow = struct {
        fn label(_: *anyopaque) []const u8 {
            return "main";
        }

        fn noop(_: *anyopaque) !void {}
        fn noopTitle(_: *anyopaque, _: []const u8) !void {}
        fn noopBool(_: *anyopaque, _: bool) !void {}
        fn noopNav(_: *anyopaque, _: window_model.ContentSource) !void {}
        fn noopMessage(_: *anyopaque, _: []const u8) !void {}
    };

    const DummyRuntime = struct {
        allocator: std.mem.Allocator,
        created_count: usize = 0,
        run_count: usize = 0,
        shutdown_count: usize = 0,
        ipc_handler: ?IpcHandler = null,
        event_handler: ?RuntimeEventHandler = null,

        fn createWindow(ptr: *anyopaque, _: WindowConfig) !RuntimeWindow {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.created_count += 1;
            return .{
                .ptr = ptr,
                .vtable = &.{
                    .label = DummyWindow.label,
                    .show = DummyWindow.noop,
                    .hide = DummyWindow.noop,
                    .focus = DummyWindow.noop,
                    .minimize = DummyWindow.noop,
                    .maximize = DummyWindow.noop,
                    .close = DummyWindow.noop,
                    .set_title = DummyWindow.noopTitle,
                    .set_always_on_top = DummyWindow.noopBool,
                    .navigate = DummyWindow.noopNav,
                    .eval_js = DummyWindow.noopMessage,
                    .emit_to_webview = DummyWindow.noopMessage,
                },
            };
        }

        fn getWindow(ptr: *anyopaque, label: []const u8) ?RuntimeWindow {
            if (!std.mem.eql(u8, label, "main")) {
                return null;
            }
            return createWindow(ptr, .{ .label = "main", .title = "Main" }) catch null;
        }

        fn listWindowLabels(ptr: *anyopaque, allocator: std.mem.Allocator) ![]const []const u8 {
            _ = ptr;
            const labels = try allocator.alloc([]const u8, 1);
            labels[0] = "main";
            return labels;
        }

        fn setIpcHandler(ptr: *anyopaque, handler: IpcHandler) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.ipc_handler = handler;
        }

        fn setEventHandler(ptr: *anyopaque, handler: RuntimeEventHandler) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.event_handler = handler;
        }

        fn run(ptr: *anyopaque) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.run_count += 1;
        }

        fn shutdown(ptr: *anyopaque) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.shutdown_count += 1;
        }

        fn name(_: *anyopaque) []const u8 {
            return "dummy-runtime";
        }
    };

    const IpcCapture = struct {
        count: usize = 0,

        fn handle(ptr: *anyopaque, _: IpcMessage) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
        }
    };

    const EventCapture = struct {
        count: usize = 0,

        fn handle(ptr: *anyopaque, _: RuntimeEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
        }
    };

    var dummy_runtime = DummyRuntime{ .allocator = std.testing.allocator };
    const runtime = Runtime{
        .ptr = @ptrCast(&dummy_runtime),
        .vtable = &.{
            .create_window = DummyRuntime.createWindow,
            .get_window = DummyRuntime.getWindow,
            .list_window_labels = DummyRuntime.listWindowLabels,
            .set_ipc_handler = DummyRuntime.setIpcHandler,
            .set_event_handler = DummyRuntime.setEventHandler,
            .run = DummyRuntime.run,
            .shutdown = DummyRuntime.shutdown,
            .name = DummyRuntime.name,
        },
    };

    var ipc_capture = IpcCapture{};
    runtime.setIpcHandler(.{ .ptr = @ptrCast(&ipc_capture), .handle = IpcCapture.handle });

    var event_capture = EventCapture{};
    runtime.setEventHandler(.{ .ptr = @ptrCast(&event_capture), .handle = EventCapture.handle });

    const window = try runtime.createWindow(.{ .label = "main", .title = "Main" });
    try std.testing.expectEqualStrings("main", window.label());
    try std.testing.expectEqualStrings("dummy-runtime", runtime.name());

    const labels = try runtime.listWindowLabels(std.testing.allocator);
    defer std.testing.allocator.free(labels);
    try std.testing.expectEqual(@as(usize, 1), labels.len);
    try std.testing.expectEqualStrings("main", labels[0]);

    try runtime.run();
    try runtime.shutdown();

    try std.testing.expectEqual(@as(usize, 1), dummy_runtime.created_count);
    try std.testing.expectEqual(@as(usize, 1), dummy_runtime.run_count);
    try std.testing.expectEqual(@as(usize, 1), dummy_runtime.shutdown_count);
    try std.testing.expect(dummy_runtime.ipc_handler != null);
    try std.testing.expect(dummy_runtime.event_handler != null);
}
