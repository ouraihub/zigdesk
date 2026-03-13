const std = @import("std");
const runtime = @import("zigdesk-runtime");

pub const BootstrapEventEnvelope = runtime.BootstrapEventEnvelope;
pub const EventScope = runtime.EventScope;

pub const InternalEvent = struct {
    name: []const u8,
    payload_json: ?[]const u8 = null,
};

pub const InternalEventHandler = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, event: InternalEvent) void,

    pub fn dispatch(self: InternalEventHandler, event: InternalEvent) void {
        self.call(self.ptr, event);
    }
};

pub const FrontendEventDispatcher = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, target_window_label: ?[]const u8, payload_json: []const u8) anyerror!void,

    pub fn dispatch(self: FrontendEventDispatcher, target_window_label: ?[]const u8, payload_json: []const u8) !void {
        return self.call(self.ptr, target_window_label, payload_json);
    }
};

pub const EventBus = struct {
    allocator: std.mem.Allocator,
    internal_handlers: std.ArrayListUnmanaged(InternalEventHandler) = .empty,
    frontend_dispatcher: ?FrontendEventDispatcher = null,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.internal_handlers.deinit(self.allocator);
    }

    pub fn setFrontendDispatcher(self: *Self, dispatcher: FrontendEventDispatcher) void {
        self.frontend_dispatcher = dispatcher;
    }

    pub fn addInternalListener(self: *Self, handler: InternalEventHandler) !void {
        try self.internal_handlers.append(self.allocator, handler);
    }

    pub fn emitInternal(self: *Self, name: []const u8, payload_json: ?[]const u8) void {
        const event = InternalEvent{ .name = name, .payload_json = payload_json };
        for (self.internal_handlers.items) |handler| {
            handler.dispatch(event);
        }
    }

    pub fn emitGlobal(self: *Self, name: []const u8, payload_json: ?[]const u8) !void {
        return self.emitFrontend(.global, null, name, payload_json);
    }

    pub fn emitToWindow(self: *Self, target_window_label: []const u8, name: []const u8, payload_json: ?[]const u8) !void {
        return self.emitFrontend(.window, target_window_label, name, payload_json);
    }

    fn emitFrontend(self: *Self, scope: EventScope, target_window_label: ?[]const u8, name: []const u8, payload_json: ?[]const u8) !void {
        const dispatcher = self.frontend_dispatcher orelse return error.NoFrontendDispatcher;
        const envelope = BootstrapEventEnvelope{
            .name = name,
            .scope = scope,
            .target_window_label = target_window_label,
            .payload_json = payload_json,
        };
        const encoded = try envelope.toJsonAlloc(self.allocator);
        defer self.allocator.free(encoded);
        try dispatcher.dispatch(target_window_label, encoded);
    }
};

test "event bus dispatches internal events to listeners" {
    const Capture = struct {
        count: usize = 0,
        latest_name: ?[]const u8 = null,

        fn call(ptr: *anyopaque, event: InternalEvent) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            self.latest_name = event.name;
        }
    };

    var bus = EventBus.init(std.testing.allocator);
    defer bus.deinit();

    var capture = Capture{};
    try bus.addInternalListener(.{ .ptr = @ptrCast(&capture), .call = Capture.call });
    bus.emitInternal("runtime.started", "{}");

    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expectEqualStrings("runtime.started", capture.latest_name.?);
}

test "event bus emits global frontend events" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        count: usize = 0,
        target_window_label: ?[]u8 = null,
        payload_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.target_window_label) |value| self.allocator.free(value);
            if (self.payload_json) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, target_window_label: ?[]const u8, payload_json: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            if (target_window_label) |label| {
                self.target_window_label = try self.allocator.dupe(u8, label);
            }
            self.payload_json = try self.allocator.dupe(u8, payload_json);
        }
    };

    var bus = EventBus.init(std.testing.allocator);
    defer bus.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    bus.setFrontendDispatcher(.{ .ptr = @ptrCast(&capture), .call = Capture.call });
    try bus.emitGlobal("sync.progress", "{\"percent\":10}");

    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expect(capture.target_window_label == null);
    try std.testing.expect(std.mem.indexOf(u8, capture.payload_json.?, "\"scope\":\"global\"") != null);
}

test "event bus emits targeted frontend events" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        target_window_label: ?[]u8 = null,
        payload_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.target_window_label) |value| self.allocator.free(value);
            if (self.payload_json) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, target_window_label: ?[]const u8, payload_json: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            if (target_window_label) |label| {
                self.target_window_label = try self.allocator.dupe(u8, label);
            }
            self.payload_json = try self.allocator.dupe(u8, payload_json);
        }
    };

    var bus = EventBus.init(std.testing.allocator);
    defer bus.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    bus.setFrontendDispatcher(.{ .ptr = @ptrCast(&capture), .call = Capture.call });
    try bus.emitToWindow("settings", "sync.progress", "{\"percent\":20}");

    try std.testing.expectEqualStrings("settings", capture.target_window_label.?);
    try std.testing.expect(std.mem.indexOf(u8, capture.payload_json.?, "\"scope\":\"window\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.payload_json.?, "\"target_window_label\":\"settings\"") != null);
}
