const std = @import("std");
const core = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");

pub fn createAppPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "app",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "app.getMetadata", .plugin_id = "app" }, .handler = .{ .ptr = @ptrFromInt(1), .call = getMetadata } },
                .{ .descriptor = .{ .name = "app.getVersion", .plugin_id = "app" }, .handler = .{ .ptr = @ptrFromInt(1), .call = getVersion } },
                .{ .descriptor = .{ .name = "app.getIdentifier", .plugin_id = "app" }, .handler = .{ .ptr = @ptrFromInt(1), .call = getIdentifier } },
                .{ .descriptor = .{ .name = "app.getPaths", .plugin_id = "app" }, .handler = .{ .ptr = @ptrFromInt(1), .call = getPaths } },
            },
            .permissions = &.{.{
                .identifier = "app.default",
                .commands = .{ .allow = &.{ "app.getMetadata", "app.getVersion", "app.getIdentifier", "app.getPaths" } },
            }},
        },
    };
}

fn loadManifest(context: core.CommandHandlerContext) !codegen.ResolvedManifest {
    const state = context.state orelse return error.MissingStateContainer;
    const manifest = (try state.get(codegen.ResolvedManifest, "core.manifest")) orelse return error.ManifestStateMissing;
    return manifest.*;
}

fn getMetadata(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const manifest = try loadManifest(context);
    return .{ .response_json = try std.fmt.allocPrint(
        context.allocator,
        "{{\"productName\":\"{s}\",\"identifier\":\"{s}\",\"version\":\"{s}\"}}",
        .{ manifest.value.productName, manifest.value.identifier, manifest.value.version },
    ), .owned_response_json = true };
}

fn getVersion(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const manifest = try loadManifest(context);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"version\":\"{s}\"}}", .{manifest.value.version}), .owned_response_json = true };
}

fn getIdentifier(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const manifest = try loadManifest(context);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"identifier\":\"{s}\"}}", .{manifest.value.identifier}), .owned_response_json = true };
}

fn getPaths(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const manifest = try loadManifest(context);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"frontendDist\":\"{s}\"}}", .{manifest.value.build.frontendDist}), .owned_response_json = true };
}

test "app plugin exposes descriptor and metadata command" {
    const registration = createAppPlugin();
    try std.testing.expectEqualStrings("app", registration.descriptor.id);
    try std.testing.expectEqual(@as(usize, 4), registration.descriptor.commands.len);
}

test "app plugin metadata command reads manifest from state" {
    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();

    try state.putValue(codegen.ResolvedManifest, "core.manifest", .{
        .platform = .windows,
        .value = .{
            .productName = "MyApp",
            .identifier = "com.example.myapp",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }} },
        },
    });

    const result = try getMetadata(@ptrFromInt(1), .{
        .allocator = std.testing.allocator,
        .state = &state,
    });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, "\"productName\":\"MyApp\"") != null);
}
