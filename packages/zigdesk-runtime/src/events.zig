const std = @import("std");

pub const RuntimeEventType = enum {
    runtime_started,
    runtime_stopped,
    window_created,
    window_close_requested,
    window_closed,
    window_focused,
    window_blurred,
    webview_navigation_requested,
    webview_navigation_committed,
    webview_navigation_completed,
    ipc_message_received,

    pub fn asText(self: RuntimeEventType) []const u8 {
        return switch (self) {
            .runtime_started => "runtime.started",
            .runtime_stopped => "runtime.stopped",
            .window_created => "window.created",
            .window_close_requested => "window.closeRequested",
            .window_closed => "window.closed",
            .window_focused => "window.focused",
            .window_blurred => "window.blurred",
            .webview_navigation_requested => "webview.navigationRequested",
            .webview_navigation_committed => "webview.navigationCommitted",
            .webview_navigation_completed => "webview.navigationCompleted",
            .ipc_message_received => "ipc.messageReceived",
        };
    }
};

pub const RuntimeEvent = struct {
    event_type: RuntimeEventType,
    window_label: ?[]const u8 = null,
    webview_label: ?[]const u8 = null,
    payload_json: ?[]const u8 = null,
};

pub const RuntimeEventHandler = struct {
    ptr: *anyopaque,
    handle: *const fn (ptr: *anyopaque, event: RuntimeEvent) void,

    pub fn dispatch(self: RuntimeEventHandler, event: RuntimeEvent) void {
        self.handle(self.ptr, event);
    }
};

test "runtime event handler dispatches stable event payload" {
    const Capture = struct {
        count: usize = 0,
        latest: ?RuntimeEventType = null,

        fn handle(ptr: *anyopaque, event: RuntimeEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            self.latest = event.event_type;
        }
    };

    var capture = Capture{};
    const handler = RuntimeEventHandler{
        .ptr = @ptrCast(&capture),
        .handle = Capture.handle,
    };

    handler.dispatch(.{ .event_type = .window_created, .window_label = "main" });

    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expect(capture.latest.? == .window_created);
}
