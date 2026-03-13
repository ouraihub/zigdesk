const std = @import("std");
const core = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");
const common = @import("common.zig");

const url_scoped_args = [_]core.ScopedArg{.{ .name = "url", .kind = .url }};
const http_commands = [_]core.PluginCommand{.{
    .descriptor = .{ .name = "http.request", .plugin_id = "http", .scoped_args = url_scoped_args[0..] },
    .handler = .{ .ptr = @ptrFromInt(1), .call = request },
}};
const http_permissions = [_]codegen.Permission{
    .{ .identifier = "http.default", .commands = .{ .allow = &.{"http.request"} } },
    .{ .identifier = "http.allowHosts", .commands = .{ .allow = &.{"http.request"} } },
};

const RequestPayload = struct {
    url: []const u8,
    method: ?[]const u8 = null,
    body_json: ?[]const u8 = null,
};

const HttpMockState = struct {
    allocator: std.mem.Allocator,
    responses: std.StringHashMapUnmanaged([]u8) = .empty,

    fn init(allocator: std.mem.Allocator) HttpMockState {
        return .{ .allocator = allocator };
    }

    fn deinit(self: *HttpMockState) void {
        var it = self.responses.iterator();
        while (it.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.responses.deinit(self.allocator);
    }
};

pub fn createHttpPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "http",
            .version = "0.1.0",
            .commands = http_commands[0..],
            .permissions = http_permissions[0..],
        },
    };
}

fn ensureState(context: core.CommandHandlerContext) !*HttpMockState {
    const state_container = context.state orelse return error.MissingStateContainer;
    if (try state_container.get(HttpMockState, "plugin.http.mock")) |state| return state;

    const owned = try context.allocator.create(HttpMockState);
    owned.* = HttpMockState.init(context.allocator);
    try state_container.putOwnedWithDeinit(HttpMockState, "plugin.http.mock", owned, struct {
        fn deinit(allocator: std.mem.Allocator, value: *HttpMockState) void {
            value.deinit();
            allocator.destroy(value);
        }
    }.deinit);
    return (try state_container.get(HttpMockState, "plugin.http.mock")).?;
}

fn request(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(RequestPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const state = try ensureState(context);

    if (state.responses.get(parsed.value.url)) |mock_response| {
        return .{ .response_json = mock_response, .owned_response_json = false };
    }

    const method = parsed.value.method orelse "GET";
    const escaped_url = try common.jsonEscape(context.allocator, parsed.value.url);
    defer context.allocator.free(escaped_url);
    const escaped_method = try common.jsonEscape(context.allocator, method);
    defer context.allocator.free(escaped_method);
    return .{ .response_json = try std.fmt.allocPrint(
        context.allocator,
        "{{\"status\":200,\"ok\":true,\"url\":\"{s}\",\"method\":\"{s}\"}}",
        .{ escaped_url, escaped_method },
    ), .owned_response_json = true };
}

test "http plugin returns mock response or echo payload" {
    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    const owned = try std.testing.allocator.create(HttpMockState);
    owned.* = HttpMockState.init(std.testing.allocator);
    try owned.responses.put(std.testing.allocator, try std.testing.allocator.dupe(u8, "https://api.example.com"), try std.testing.allocator.dupe(u8, "{\"status\":201,\"ok\":true}"));
    try state.putOwnedWithDeinit(HttpMockState, "plugin.http.mock", owned, struct {
        fn deinit(allocator: std.mem.Allocator, value: *HttpMockState) void {
            value.deinit();
            allocator.destroy(value);
        }
    }.deinit);

    const mock_result = try request(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"url\":\"https://api.example.com\"}" });
    try std.testing.expect(std.mem.indexOf(u8, mock_result.response_json.?, "201") != null);

    const echo_result = try request(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"url\":\"https://other.example.com\",\"method\":\"POST\"}" });
    defer if (echo_result.owned_response_json and echo_result.response_json != null) std.testing.allocator.free(echo_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, echo_result.response_json.?, "POST") != null);
}
