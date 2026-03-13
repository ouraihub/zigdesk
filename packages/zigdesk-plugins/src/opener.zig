const std = @import("std");
const core = @import("zigdesk-core");
const common = @import("common.zig");

const OpenerState = struct {
    allocator: std.mem.Allocator,
    last_url: ?[]u8 = null,
    last_path: ?[]u8 = null,

    fn init(allocator: std.mem.Allocator) OpenerState {
        return .{ .allocator = allocator };
    }

    fn deinit(self: *OpenerState) void {
        if (self.last_url) |value| self.allocator.free(value);
        if (self.last_path) |value| self.allocator.free(value);
    }
};

const UrlPayload = struct { url: []const u8 };
const PathPayload = struct { path: []const u8 };

pub fn createOpenerPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "opener",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "opener.openUrl", .plugin_id = "opener", .scoped_args = &.{.{ .name = "url", .kind = .url }} }, .handler = .{ .ptr = @ptrFromInt(1), .call = openUrl } },
                .{ .descriptor = .{ .name = "opener.openPath", .plugin_id = "opener", .scoped_args = &.{.{ .name = "path", .kind = .path }} }, .handler = .{ .ptr = @ptrFromInt(1), .call = openPath } },
            },
            .permissions = &.{
                .{ .identifier = "opener.openExternalUrl", .commands = .{ .allow = &.{"opener.openUrl"} } },
                .{ .identifier = "opener.openWorkspacePath", .commands = .{ .allow = &.{"opener.openPath"} } },
            },
        },
    };
}

fn ensureState(context: core.CommandHandlerContext) !*OpenerState {
    const state_container = context.state orelse return error.MissingStateContainer;
    if (try state_container.get(OpenerState, "plugin.opener.mock")) |state| return state;

    const owned = try context.allocator.create(OpenerState);
    owned.* = OpenerState.init(context.allocator);
    try state_container.putOwnedWithDeinit(OpenerState, "plugin.opener.mock", owned, struct {
        fn deinit(allocator: std.mem.Allocator, value: *OpenerState) void {
            value.deinit();
            allocator.destroy(value);
        }
    }.deinit);
    return (try state_container.get(OpenerState, "plugin.opener.mock")).?;
}

fn openUrl(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(UrlPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const state = try ensureState(context);
    if (state.last_url) |value| context.allocator.free(value);
    state.last_url = try context.allocator.dupe(u8, parsed.value.url);
    const escaped = try common.jsonEscape(context.allocator, parsed.value.url);
    defer context.allocator.free(escaped);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"openedUrl\":\"{s}\"}}", .{escaped}), .owned_response_json = true };
}

fn openPath(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(PathPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const state = try ensureState(context);
    if (state.last_path) |value| context.allocator.free(value);
    state.last_path = try context.allocator.dupe(u8, parsed.value.path);
    const escaped = try common.jsonEscape(context.allocator, parsed.value.path);
    defer context.allocator.free(escaped);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"openedPath\":\"{s}\"}}", .{escaped}), .owned_response_json = true };
}

test "opener plugin stores last opened url and path" {
    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();

    const url_result = try openUrl(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"url\":\"https://example.com\"}" });
    defer if (url_result.owned_response_json and url_result.response_json != null) std.testing.allocator.free(url_result.response_json.?);
    const path_result = try openPath(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"path\":\"/tmp/file.md\"}" });
    defer if (path_result.owned_response_json and path_result.response_json != null) std.testing.allocator.free(path_result.response_json.?);

    const opener_state = (try state.get(OpenerState, "plugin.opener.mock")).?;
    try std.testing.expectEqualStrings("https://example.com", opener_state.last_url.?);
    try std.testing.expectEqualStrings("/tmp/file.md", opener_state.last_path.?);
}
