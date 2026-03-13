const std = @import("std");
const core = @import("zigdesk-core");

pub fn createWindowPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "window",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "window.show", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = show } },
                .{ .descriptor = .{ .name = "window.hide", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = hide } },
                .{ .descriptor = .{ .name = "window.focus", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = focus } },
                .{ .descriptor = .{ .name = "window.minimize", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = minimize } },
                .{ .descriptor = .{ .name = "window.maximize", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = maximize } },
                .{ .descriptor = .{ .name = "window.close", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = close } },
                .{ .descriptor = .{ .name = "window.setTitle", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = setTitle } },
                .{ .descriptor = .{ .name = "window.getCurrent", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = getCurrent } },
                .{ .descriptor = .{ .name = "window.list", .plugin_id = "window" }, .handler = .{ .ptr = @ptrFromInt(1), .call = list } },
            },
            .permissions = &.{
                .{ .identifier = "window.default", .commands = .{ .allow = &.{ "window.show", "window.hide", "window.focus", "window.minimize", "window.maximize", "window.getCurrent", "window.list" } } },
                .{ .identifier = "window.allowSetTitle", .commands = .{ .allow = &.{"window.setTitle"} } },
                .{ .identifier = "window.allowClose", .commands = .{ .allow = &.{"window.close"} } },
            },
        },
    };
}

fn currentWindow(context: core.CommandHandlerContext) !*core.WindowModel {
    const registry = context.window_registry orelse return error.MissingWindowRegistry;
    const label = context.window_label orelse return error.MissingWindowLabel;
    return registry.getWindow(label) orelse error.WindowNotFound;
}

fn show(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.show();
    return .{};
}

fn hide(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.hide();
    return .{};
}

fn focus(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.focus();
    return .{};
}

fn minimize(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.minimize();
    return .{};
}

fn maximize(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.maximize();
    return .{};
}

fn close(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    if (win.runtime_window) |runtime_window| try runtime_window.close();
    return .{};
}

fn setTitle(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    const payload = context.payload_json orelse return error.MissingPayload;
    const Parsed = struct { title: []const u8 };
    var parsed = try std.json.parseFromSlice(Parsed, context.allocator, payload, .{});
    defer parsed.deinit();
    if (win.runtime_window) |runtime_window| try runtime_window.setTitle(parsed.value.title);
    return .{};
}

fn getCurrent(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const win = try currentWindow(context);
    return .{ .response_json = try std.fmt.allocPrint(
        context.allocator,
        "{{\"label\":\"{s}\",\"title\":\"{s}\",\"webviewLabel\":\"{s}\"}}",
        .{ win.label, win.title, win.webview_label },
    ), .owned_response_json = true };
}

fn list(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const registry = context.window_registry orelse return error.MissingWindowRegistry;
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(context.allocator);
    const writer = buffer.writer(context.allocator);
    try writer.writeByte('[');
    for (registry.listWindows(), 0..) |win, index| {
        if (index > 0) try writer.writeByte(',');
        try writer.print("{{\"label\":\"{s}\",\"title\":\"{s}\"}}", .{ win.label, win.title });
    }
    try writer.writeByte(']');
    return .{ .response_json = try buffer.toOwnedSlice(context.allocator), .owned_response_json = true };
}

test "window plugin exposes expected commands" {
    const registration = createWindowPlugin();
    try std.testing.expectEqualStrings("window", registration.descriptor.id);
    try std.testing.expect(registration.descriptor.commands.len >= 9);
}

test "window plugin getCurrent and list return window payloads" {
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();
    const runtime_value = mock_runtime.asRuntime();
    const runtime_window = try runtime_value.createWindow(.{ .label = "main", .title = "Main" });

    var registry = core.WindowRegistry.init(std.testing.allocator);
    defer registry.deinit();
    try registry.registerWindow(.{
        .label = "main",
        .title = "Main",
        .webview_label = "main",
        .runtime_window = runtime_window,
        .state = .ready,
    });

    const current = try getCurrent(@ptrFromInt(1), .{
        .allocator = std.testing.allocator,
        .window_label = "main",
        .window_registry = &registry,
    });
    defer if (current.owned_response_json and current.response_json != null) std.testing.allocator.free(current.response_json.?);

    const listed = try list(@ptrFromInt(1), .{
        .allocator = std.testing.allocator,
        .window_registry = &registry,
    });
    defer if (listed.owned_response_json and listed.response_json != null) std.testing.allocator.free(listed.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, current.response_json.?, "\"label\":\"main\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, listed.response_json.?, "\"title\":\"Main\"") != null);
}
