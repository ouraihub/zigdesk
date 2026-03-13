const std = @import("std");
const core = @import("zigdesk-core");

pub fn createEventPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "event",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "event.emit", .plugin_id = "event" }, .handler = .{ .ptr = @ptrFromInt(1), .call = emit } },
                .{ .descriptor = .{ .name = "event.emitTo", .plugin_id = "event" }, .handler = .{ .ptr = @ptrFromInt(1), .call = emitTo } },
                .{ .descriptor = .{ .name = "event.listen", .plugin_id = "event" }, .handler = .{ .ptr = @ptrFromInt(1), .call = listen } },
                .{ .descriptor = .{ .name = "event.once", .plugin_id = "event" }, .handler = .{ .ptr = @ptrFromInt(1), .call = once } },
                .{ .descriptor = .{ .name = "event.unlisten", .plugin_id = "event" }, .handler = .{ .ptr = @ptrFromInt(1), .call = unlisten } },
            },
            .permissions = &.{.{
                .identifier = "event.default",
                .commands = .{ .allow = &.{ "event.emit", "event.emitTo", "event.listen", "event.once", "event.unlisten" } },
            }},
        },
    };
}

const EmitPayload = struct {
    name: []const u8,
    payload_json: ?[]const u8 = null,
};

const EmitToPayload = struct {
    name: []const u8,
    target_window_label: []const u8,
    payload_json: ?[]const u8 = null,
};

fn emit(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const bus = context.event_bus orelse return error.MissingEventBus;
    const payload = context.payload_json orelse return error.MissingPayload;
    var parsed = try std.json.parseFromSlice(EmitPayload, context.allocator, payload, .{});
    defer parsed.deinit();
    try bus.emitGlobal(parsed.value.name, parsed.value.payload_json);
    return .{};
}

fn emitTo(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const bus = context.event_bus orelse return error.MissingEventBus;
    const payload = context.payload_json orelse return error.MissingPayload;
    var parsed = try std.json.parseFromSlice(EmitToPayload, context.allocator, payload, .{});
    defer parsed.deinit();
    try bus.emitToWindow(parsed.value.target_window_label, parsed.value.name, parsed.value.payload_json);
    return .{};
}

fn listen(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return ack(context, "listen is handled by Web SDK bridge");
}

fn once(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return ack(context, "once is handled by Web SDK bridge");
}

fn unlisten(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return ack(context, "unlisten is handled by Web SDK bridge");
}

fn ack(context: core.CommandHandlerContext, message: []const u8) !core.CommandResult {
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"ack\":\"{s}\"}}", .{message}), .owned_response_json = true };
}

test "event plugin exposes expected commands" {
    const registration = createEventPlugin();
    try std.testing.expectEqualStrings("event", registration.descriptor.id);
    try std.testing.expectEqual(@as(usize, 5), registration.descriptor.commands.len);
}

test "event plugin emitTo uses frontend dispatcher" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        payload_json: ?[]u8 = null,

        fn deinit(self: *@This()) void {
            if (self.payload_json) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, _: ?[]const u8, payload_json: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.payload_json = try self.allocator.dupe(u8, payload_json);
        }
    };

    var bus = core.EventBus.init(std.testing.allocator);
    defer bus.deinit();
    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    bus.setFrontendDispatcher(.{ .ptr = @ptrCast(&capture), .call = Capture.call });

    _ = try emitTo(@ptrFromInt(1), .{
        .allocator = std.testing.allocator,
        .event_bus = &bus,
        .payload_json = "{\"name\":\"demo.event\",\"target_window_label\":\"settings\",\"payload_json\":\"{\\\"ok\\\":true}\"}",
    });

    try std.testing.expect(capture.payload_json != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.payload_json.?, "demo.event") != null);
}
