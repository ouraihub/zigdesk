const std = @import("std");
const content_source_model = @import("content_source.zig");

pub const ContentSource = content_source_model.ContentSource;

pub const WindowConfig = struct {
    label: []const u8,
    title: []const u8,
    width: u32 = 1280,
    height: u32 = 800,
    visible: bool = true,
    resizable: bool = true,
    always_on_top: bool = false,
    webview_label: ?[]const u8 = null,
    content_source: ?ContentSource = null,
};

pub const RuntimeWindow = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        label: *const fn (ptr: *anyopaque) []const u8,
        show: *const fn (ptr: *anyopaque) anyerror!void,
        hide: *const fn (ptr: *anyopaque) anyerror!void,
        focus: *const fn (ptr: *anyopaque) anyerror!void,
        minimize: *const fn (ptr: *anyopaque) anyerror!void,
        maximize: *const fn (ptr: *anyopaque) anyerror!void,
        close: *const fn (ptr: *anyopaque) anyerror!void,
        set_title: *const fn (ptr: *anyopaque, title: []const u8) anyerror!void,
        set_always_on_top: *const fn (ptr: *anyopaque, flag: bool) anyerror!void,
        navigate: *const fn (ptr: *anyopaque, source: ContentSource) anyerror!void,
        eval_js: *const fn (ptr: *anyopaque, script: []const u8) anyerror!void,
        emit_to_webview: *const fn (ptr: *anyopaque, message: []const u8) anyerror!void,
    };

    pub fn label(self: RuntimeWindow) []const u8 {
        return self.vtable.label(self.ptr);
    }

    pub fn show(self: RuntimeWindow) !void {
        return self.vtable.show(self.ptr);
    }

    pub fn hide(self: RuntimeWindow) !void {
        return self.vtable.hide(self.ptr);
    }

    pub fn focus(self: RuntimeWindow) !void {
        return self.vtable.focus(self.ptr);
    }

    pub fn minimize(self: RuntimeWindow) !void {
        return self.vtable.minimize(self.ptr);
    }

    pub fn maximize(self: RuntimeWindow) !void {
        return self.vtable.maximize(self.ptr);
    }

    pub fn close(self: RuntimeWindow) !void {
        return self.vtable.close(self.ptr);
    }

    pub fn setTitle(self: RuntimeWindow, title: []const u8) !void {
        return self.vtable.set_title(self.ptr, title);
    }

    pub fn setAlwaysOnTop(self: RuntimeWindow, flag: bool) !void {
        return self.vtable.set_always_on_top(self.ptr, flag);
    }

    pub fn navigate(self: RuntimeWindow, source: ContentSource) !void {
        return self.vtable.navigate(self.ptr, source);
    }

    pub fn evalJs(self: RuntimeWindow, script: []const u8) !void {
        return self.vtable.eval_js(self.ptr, script);
    }

    pub fn emitToWebview(self: RuntimeWindow, message: []const u8) !void {
        return self.vtable.emit_to_webview(self.ptr, message);
    }
};

test "runtime window wrapper delegates to vtable" {
    const DummyWindow = struct {
        show_count: usize = 0,
        hide_count: usize = 0,
        emitted_count: usize = 0,

        fn label(_: *anyopaque) []const u8 {
            return "main";
        }

        fn show(ptr: *anyopaque) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.show_count += 1;
        }

        fn hide(ptr: *anyopaque) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.hide_count += 1;
        }

        fn focus(_: *anyopaque) !void {}
        fn minimize(_: *anyopaque) !void {}
        fn maximize(_: *anyopaque) !void {}
        fn close(_: *anyopaque) !void {}
        fn setTitle(_: *anyopaque, _: []const u8) !void {}
        fn setAlwaysOnTop(_: *anyopaque, _: bool) !void {}
        fn navigate(_: *anyopaque, _: ContentSource) !void {}
        fn evalJs(_: *anyopaque, _: []const u8) !void {}

        fn emitToWebview(ptr: *anyopaque, _: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.emitted_count += 1;
        }
    };

    var dummy = DummyWindow{};
    const window = RuntimeWindow{
        .ptr = @ptrCast(&dummy),
        .vtable = &.{
            .label = DummyWindow.label,
            .show = DummyWindow.show,
            .hide = DummyWindow.hide,
            .focus = DummyWindow.focus,
            .minimize = DummyWindow.minimize,
            .maximize = DummyWindow.maximize,
            .close = DummyWindow.close,
            .set_title = DummyWindow.setTitle,
            .set_always_on_top = DummyWindow.setAlwaysOnTop,
            .navigate = DummyWindow.navigate,
            .eval_js = DummyWindow.evalJs,
            .emit_to_webview = DummyWindow.emitToWebview,
        },
    };

    try std.testing.expectEqualStrings("main", window.label());
    try window.show();
    try window.hide();
    try window.setTitle("Zigdesk");
    try window.setAlwaysOnTop(true);
    try window.navigate(.{ .dev_server = "http://localhost:5173" });
    try window.evalJs("window.test = true");
    try window.emitToWebview("{\"kind\":\"pong\"}");

    try std.testing.expectEqual(@as(usize, 1), dummy.show_count);
    try std.testing.expectEqual(@as(usize, 1), dummy.hide_count);
    try std.testing.expectEqual(@as(usize, 1), dummy.emitted_count);
}
