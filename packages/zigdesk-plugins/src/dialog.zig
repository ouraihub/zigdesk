const std = @import("std");
const core = @import("zigdesk-core");

const DialogState = struct {
    next_open_file: ?[]const u8 = null,
    next_open_directory: ?[]const u8 = null,
    next_save_file: ?[]const u8 = null,
    confirm_result: bool = true,
};

pub fn createDialogPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "dialog",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "dialog.openFile", .plugin_id = "dialog" }, .handler = .{ .ptr = @ptrFromInt(1), .call = openFile } },
                .{ .descriptor = .{ .name = "dialog.openDirectory", .plugin_id = "dialog" }, .handler = .{ .ptr = @ptrFromInt(1), .call = openDirectory } },
                .{ .descriptor = .{ .name = "dialog.saveFile", .plugin_id = "dialog" }, .handler = .{ .ptr = @ptrFromInt(1), .call = saveFile } },
                .{ .descriptor = .{ .name = "dialog.message", .plugin_id = "dialog" }, .handler = .{ .ptr = @ptrFromInt(1), .call = message } },
                .{ .descriptor = .{ .name = "dialog.confirm", .plugin_id = "dialog" }, .handler = .{ .ptr = @ptrFromInt(1), .call = confirm } },
            },
            .permissions = &.{.{ .identifier = "dialog.default", .commands = .{ .allow = &.{ "dialog.openFile", "dialog.openDirectory", "dialog.saveFile", "dialog.message", "dialog.confirm" } } }},
        },
    };
}

fn getDialogState(context: core.CommandHandlerContext) !*DialogState {
    const state = context.state orelse return error.MissingStateContainer;
    return (try state.get(DialogState, "plugin.dialog.mock")) orelse error.DialogStateMissing;
}

fn openFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const state = try getDialogState(context);
    return responsePath(context, state.next_open_file);
}

fn openDirectory(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const state = try getDialogState(context);
    return responsePath(context, state.next_open_directory);
}

fn saveFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const state = try getDialogState(context);
    return responsePath(context, state.next_save_file);
}

fn message(_: *anyopaque, _: core.CommandHandlerContext) !core.CommandResult {
    return .{ .response_json = "{\"ack\":true}", .owned_response_json = false };
}

fn confirm(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const state = try getDialogState(context);
    return .{ .response_json = if (state.confirm_result) "{\"confirmed\":true}" else "{\"confirmed\":false}" };
}

fn responsePath(context: core.CommandHandlerContext, path: ?[]const u8) !core.CommandResult {
    if (path) |value| {
        return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"path\":\"{s}\"}}", .{value}), .owned_response_json = true };
    }
    return .{ .response_json = "{\"path\":null}", .owned_response_json = false };
}

test "dialog plugin open and confirm commands use mock state" {
    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue(DialogState, "plugin.dialog.mock", .{
        .next_open_file = "C:/tmp/file.md",
        .confirm_result = false,
    });

    const open_result = try openFile(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state });
    defer if (open_result.owned_response_json and open_result.response_json != null) std.testing.allocator.free(open_result.response_json.?);
    const confirm_result_value = try confirm(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state });

    try std.testing.expect(std.mem.indexOf(u8, open_result.response_json.?, "file.md") != null);
    try std.testing.expect(std.mem.indexOf(u8, confirm_result_value.response_json.?, "false") != null);
}
