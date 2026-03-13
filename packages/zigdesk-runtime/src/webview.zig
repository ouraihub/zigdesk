const std = @import("std");

pub const RuntimeWebview = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        label: *const fn (ptr: *anyopaque) []const u8,
        current_url: *const fn (ptr: *anyopaque) ?[]const u8,
        reload: *const fn (ptr: *anyopaque) anyerror!void,
        eval_js: *const fn (ptr: *anyopaque, script: []const u8) anyerror!void,
        send: *const fn (ptr: *anyopaque, message: []const u8) anyerror!void,
    };

    pub fn label(self: RuntimeWebview) []const u8 {
        return self.vtable.label(self.ptr);
    }

    pub fn currentUrl(self: RuntimeWebview) ?[]const u8 {
        return self.vtable.current_url(self.ptr);
    }

    pub fn reload(self: RuntimeWebview) !void {
        return self.vtable.reload(self.ptr);
    }

    pub fn evalJs(self: RuntimeWebview, script: []const u8) !void {
        return self.vtable.eval_js(self.ptr, script);
    }

    pub fn send(self: RuntimeWebview, message: []const u8) !void {
        return self.vtable.send(self.ptr, message);
    }
};

test "runtime webview wrapper delegates to vtable" {
    const DummyWebview = struct {
        eval_count: usize = 0,
        send_count: usize = 0,

        fn label(_: *anyopaque) []const u8 {
            return "main";
        }

        fn currentUrl(_: *anyopaque) ?[]const u8 {
            return "app://local";
        }

        fn reload(_: *anyopaque) !void {}

        fn evalJs(ptr: *anyopaque, _: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.eval_count += 1;
        }

        fn send(ptr: *anyopaque, _: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.send_count += 1;
        }
    };

    var dummy = DummyWebview{};
    const webview = RuntimeWebview{
        .ptr = @ptrCast(&dummy),
        .vtable = &.{
            .label = DummyWebview.label,
            .current_url = DummyWebview.currentUrl,
            .reload = DummyWebview.reload,
            .eval_js = DummyWebview.evalJs,
            .send = DummyWebview.send,
        },
    };

    try std.testing.expectEqualStrings("main", webview.label());
    try std.testing.expectEqualStrings("app://local", webview.currentUrl().?);
    try webview.reload();
    try webview.evalJs("window.test = 1");
    try webview.send("{\"kind\":\"ping\"}");

    try std.testing.expectEqual(@as(usize, 1), dummy.eval_count);
    try std.testing.expectEqual(@as(usize, 1), dummy.send_count);
}
