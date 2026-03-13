const std = @import("std");
const runtime = @import("zigdesk-runtime");

pub const BootstrapErrorPayload = runtime.BootstrapErrorPayload;
pub const BootstrapChannelEnvelope = runtime.BootstrapChannelEnvelope;
pub const PayloadType = runtime.PayloadType;
pub const ChannelFrameKind = runtime.ChannelFrameKind;

pub const ChannelState = enum {
    open,
    ending,
    closed,
    errored,
    cancelled,
};

pub const ChannelModel = struct {
    id: []const u8,
    window_label: []const u8,
    payload_type: PayloadType = .json,
    sequence: u64 = 0,
    state: ChannelState = .open,
};

pub const FrontendChannelDispatcher = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, target_window_label: []const u8, payload_json: []const u8) anyerror!void,

    pub fn dispatch(self: FrontendChannelDispatcher, target_window_label: []const u8, payload_json: []const u8) !void {
        return self.call(self.ptr, target_window_label, payload_json);
    }
};

pub const ChannelHub = struct {
    allocator: std.mem.Allocator,
    channels: std.ArrayListUnmanaged(ChannelModel) = .empty,
    frontend_dispatcher: ?FrontendChannelDispatcher = null,
    next_channel_id: u64 = 1,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        for (self.channels.items) |channel| {
            self.allocator.free(channel.id);
            self.allocator.free(channel.window_label);
        }
        self.channels.deinit(self.allocator);
    }

    pub fn setFrontendDispatcher(self: *Self, dispatcher: FrontendChannelDispatcher) void {
        self.frontend_dispatcher = dispatcher;
    }

    pub fn createChannel(self: *Self, window_label: []const u8, payload_type: PayloadType) ![]const u8 {
        const channel_id = try std.fmt.allocPrint(self.allocator, "ch_{d}", .{self.next_channel_id});
        errdefer self.allocator.free(channel_id);

        self.next_channel_id += 1;
        try self.channels.append(self.allocator, .{
            .id = channel_id,
            .window_label = try self.allocator.dupe(u8, window_label),
            .payload_type = payload_type,
        });

        return self.channels.items[self.channels.items.len - 1].id;
    }

    pub fn getChannel(self: *Self, channel_id: []const u8) ?*ChannelModel {
        for (self.channels.items) |*channel| {
            if (std.mem.eql(u8, channel.id, channel_id)) return channel;
        }
        return null;
    }

    pub fn sendData(self: *Self, channel_id: []const u8, payload_json: []const u8) !void {
        var channel = self.getChannel(channel_id) orelse return error.ChannelNotFound;
        if (channel.state != .open) return error.InvalidChannelState;

        channel.sequence += 1;
        try self.dispatchEnvelope(channel, .{
            .channel_id = channel.id,
            .sequence = channel.sequence,
            .frame_kind = .data,
            .payload_type = channel.payload_type,
            .payload_json = payload_json,
        });
    }

    pub fn sendError(self: *Self, channel_id: []const u8, error_payload: BootstrapErrorPayload) !void {
        var channel = self.getChannel(channel_id) orelse return error.ChannelNotFound;
        if (channel.state != .open and channel.state != .ending) return error.InvalidChannelState;

        channel.sequence += 1;
        channel.state = .errored;
        try self.dispatchEnvelope(channel, .{
            .channel_id = channel.id,
            .sequence = channel.sequence,
            .frame_kind = .@"error",
            .payload_type = channel.payload_type,
            .@"error" = error_payload,
        });
    }

    pub fn endChannel(self: *Self, channel_id: []const u8) !void {
        var channel = self.getChannel(channel_id) orelse return error.ChannelNotFound;
        if (channel.state != .open and channel.state != .ending) return error.InvalidChannelState;

        channel.state = .ending;
        channel.sequence += 1;
        try self.dispatchEnvelope(channel, .{
            .channel_id = channel.id,
            .sequence = channel.sequence,
            .frame_kind = .end,
            .payload_type = channel.payload_type,
        });
        channel.state = .closed;
    }

    pub fn cancelChannel(self: *Self, channel_id: []const u8) !void {
        var channel = self.getChannel(channel_id) orelse return error.ChannelNotFound;
        if (channel.state == .closed or channel.state == .errored or channel.state == .cancelled) {
            return error.InvalidChannelState;
        }
        channel.state = .cancelled;
    }

    fn dispatchEnvelope(self: *Self, channel: *ChannelModel, envelope: BootstrapChannelEnvelope) !void {
        const dispatcher = self.frontend_dispatcher orelse return error.NoFrontendDispatcher;
        const encoded = try envelope.toJsonAlloc(self.allocator);
        defer self.allocator.free(encoded);
        try dispatcher.dispatch(channel.window_label, encoded);
    }
};

test "channel hub supports create data and end flow" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        count: usize = 0,
        latest_window_label: ?[]u8 = null,
        latest_payload_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.latest_window_label) |value| self.allocator.free(value);
            if (self.latest_payload_json) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, target_window_label: []const u8, payload_json: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            if (self.latest_window_label) |value| self.allocator.free(value);
            if (self.latest_payload_json) |value| self.allocator.free(value);
            self.latest_window_label = try self.allocator.dupe(u8, target_window_label);
            self.latest_payload_json = try self.allocator.dupe(u8, payload_json);
        }
    };

    var hub = ChannelHub.init(std.testing.allocator);
    defer hub.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    hub.setFrontendDispatcher(.{ .ptr = @ptrCast(&capture), .call = Capture.call });
    const channel_id = try hub.createChannel("main", .json);

    try hub.sendData(channel_id, "{\"chunk\":1}");
    try hub.endChannel(channel_id);

    try std.testing.expectEqual(@as(usize, 2), capture.count);
    try std.testing.expectEqualStrings("main", capture.latest_window_label.?);
    try std.testing.expect(std.mem.indexOf(u8, capture.latest_payload_json.?, "\"frame_kind\":\"end\"") != null);
    try std.testing.expect(hub.getChannel(channel_id).?.state == .closed);
}

test "channel hub supports error flow" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        latest_payload_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.latest_payload_json) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, _: []const u8, payload_json: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            if (self.latest_payload_json) |value| self.allocator.free(value);
            self.latest_payload_json = try self.allocator.dupe(u8, payload_json);
        }
    };

    var hub = ChannelHub.init(std.testing.allocator);
    defer hub.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    hub.setFrontendDispatcher(.{ .ptr = @ptrCast(&capture), .call = Capture.call });

    const channel_id = try hub.createChannel("main", .json);
    try hub.sendError(channel_id, .{ .code = "IO_ERROR", .message = "stream interrupted" });

    try std.testing.expect(hub.getChannel(channel_id).?.state == .errored);
    try std.testing.expect(std.mem.indexOf(u8, capture.latest_payload_json.?, "\"frame_kind\":\"error\"") != null);
}

test "channel hub cancels and rejects follow-up data" {
    var hub = ChannelHub.init(std.testing.allocator);
    defer hub.deinit();

    hub.setFrontendDispatcher(.{ .ptr = @ptrFromInt(1), .call = struct {
        fn call(_: *anyopaque, _: []const u8, _: []const u8) !void {}
    }.call });

    const channel_id = try hub.createChannel("main", .json);
    try hub.cancelChannel(channel_id);
    try std.testing.expect(hub.getChannel(channel_id).?.state == .cancelled);
    try std.testing.expectError(error.InvalidChannelState, hub.sendData(channel_id, "{\"chunk\":2}"));
}
