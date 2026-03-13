const std = @import("std");
const builtin = @import("builtin");
const core = @import("zigdesk-core");
const common = @import("common.zig");

pub fn createOsPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "os",
            .version = "0.1.0",
            .commands = &.{
                .{ .descriptor = .{ .name = "os.platform", .plugin_id = "os" }, .handler = .{ .ptr = @ptrFromInt(1), .call = platform } },
                .{ .descriptor = .{ .name = "os.arch", .plugin_id = "os" }, .handler = .{ .ptr = @ptrFromInt(1), .call = arch } },
                .{ .descriptor = .{ .name = "os.version", .plugin_id = "os" }, .handler = .{ .ptr = @ptrFromInt(1), .call = version } },
                .{ .descriptor = .{ .name = "os.locale", .plugin_id = "os" }, .handler = .{ .ptr = @ptrFromInt(1), .call = locale } },
            },
            .permissions = &.{.{ .identifier = "os.default", .commands = .{ .allow = &.{ "os.platform", "os.arch", "os.version", "os.locale" } } }},
        },
    };
}

fn platform(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"platform\":\"{s}\"}}", .{@tagName(builtin.os.tag)}), .owned_response_json = true };
}

fn arch(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"arch\":\"{s}\"}}", .{@tagName(builtin.cpu.arch)}), .owned_response_json = true };
}

fn version(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"version\":\"{s}\"}}", .{builtin.zig_version_string}), .owned_response_json = true };
}

fn locale(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const value = std.process.getEnvVarOwned(context.allocator, "LANG") catch try context.allocator.dupe(u8, "unknown");
    defer context.allocator.free(value);
    const escaped = try common.jsonEscape(context.allocator, value);
    defer context.allocator.free(escaped);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"locale\":\"{s}\"}}", .{escaped}), .owned_response_json = true };
}

test "os plugin returns basic readonly system info" {
    const platform_result = try platform(@ptrFromInt(1), .{ .allocator = std.testing.allocator });
    defer if (platform_result.owned_response_json and platform_result.response_json != null) std.testing.allocator.free(platform_result.response_json.?);
    const arch_result = try arch(@ptrFromInt(1), .{ .allocator = std.testing.allocator });
    defer if (arch_result.owned_response_json and arch_result.response_json != null) std.testing.allocator.free(arch_result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, platform_result.response_json.?, "platform") != null);
    try std.testing.expect(std.mem.indexOf(u8, arch_result.response_json.?, "arch") != null);
}
