const std = @import("std");
const foundation = @import("zigdesk-foundation");
const model = @import("model.zig");

pub const CapabilityMatch = model.CapabilityMatch;
pub const Permission = model.Permission;
pub const PermissionResolution = model.PermissionResolution;

pub const PermissionResolver = struct {
    pub fn resolve(
        allocator: std.mem.Allocator,
        capability_matches: []const CapabilityMatch,
        permissions: []const Permission,
        command_name: []const u8,
    ) !PermissionResolution {
        var capability_ids = std.ArrayListUnmanaged([]const u8).empty;
        var permission_ids = std.ArrayListUnmanaged([]const u8).empty;
        var matched_permissions = std.ArrayListUnmanaged(Permission).empty;

        errdefer capability_ids.deinit(allocator);
        errdefer permission_ids.deinit(allocator);
        errdefer matched_permissions.deinit(allocator);

        for (capability_matches) |capability_match| {
            var capability_contributed = false;

            for (capability_match.permissions) |permission_id| {
                const permission = findPermissionByIdentifier(permissions, permission_id) orelse continue;
                if (!allowsCommand(permission, command_name)) continue;

                try appendUniqueString(&permission_ids, allocator, permission.identifier);
                try appendUniquePermission(&matched_permissions, allocator, permission);
                capability_contributed = true;
            }

            if (capability_contributed) {
                try appendUniqueString(&capability_ids, allocator, capability_match.capability_identifier);
            }
        }

        return .{
            .allocator = allocator,
            .allow = matched_permissions.items.len > 0,
            .reason = if (matched_permissions.items.len > 0) null else foundation.ErrorCodes.AUTHORITY_DENIED,
            .matched_capabilities = try capability_ids.toOwnedSlice(allocator),
            .matched_permissions = try permission_ids.toOwnedSlice(allocator),
            .permissions = try matched_permissions.toOwnedSlice(allocator),
        };
    }
};

fn findPermissionByIdentifier(permissions: []const Permission, identifier: []const u8) ?Permission {
    for (permissions) |permission| {
        if (std.mem.eql(u8, permission.identifier, identifier)) return permission;
    }
    return null;
}

fn allowsCommand(permission: Permission, command_name: []const u8) bool {
    for (permission.commands.allow) |candidate| {
        if (std.mem.eql(u8, candidate, command_name)) return true;
    }
    return false;
}

fn appendUniqueString(list: *std.ArrayListUnmanaged([]const u8), allocator: std.mem.Allocator, value: []const u8) !void {
    for (list.items) |existing| {
        if (std.mem.eql(u8, existing, value)) return;
    }
    try list.append(allocator, value);
}

fn appendUniquePermission(list: *std.ArrayListUnmanaged(Permission), allocator: std.mem.Allocator, value: Permission) !void {
    for (list.items) |existing| {
        if (std.mem.eql(u8, existing.identifier, value.identifier)) return;
    }
    try list.append(allocator, value);
}

test "permission resolver keeps only permissions that allow command" {
    const capability_matches = [_]CapabilityMatch{
        .{ .capability_identifier = "main-desktop", .permissions = &.{ "fs.readWorkspace", "window.default" } },
    };
    const permissions = [_]Permission{
        .{ .identifier = "fs.readWorkspace", .commands = .{ .allow = &.{"fs.readTextFile"} } },
        .{ .identifier = "window.default", .commands = .{ .allow = &.{"window.show"} } },
    };

    var resolution = try PermissionResolver.resolve(
        std.testing.allocator,
        capability_matches[0..],
        permissions[0..],
        "fs.readTextFile",
    );
    defer resolution.deinit();

    try std.testing.expect(resolution.allow);
    try std.testing.expectEqual(@as(usize, 1), resolution.permissions.len);
    try std.testing.expectEqualStrings("fs.readWorkspace", resolution.matched_permissions[0]);
    try std.testing.expectEqualStrings("main-desktop", resolution.matched_capabilities[0]);
}

test "permission resolver deduplicates permissions across capabilities" {
    const capability_matches = [_]CapabilityMatch{
        .{ .capability_identifier = "main-desktop", .permissions = &.{"fs.readWorkspace"} },
        .{ .capability_identifier = "editor-desktop", .permissions = &.{ "fs.readWorkspace", "fs.extra" } },
    };
    const permissions = [_]Permission{
        .{ .identifier = "fs.readWorkspace", .commands = .{ .allow = &.{"fs.readTextFile"} } },
        .{ .identifier = "fs.extra", .commands = .{ .allow = &.{"fs.readTextFile"} } },
    };

    var resolution = try PermissionResolver.resolve(
        std.testing.allocator,
        capability_matches[0..],
        permissions[0..],
        "fs.readTextFile",
    );
    defer resolution.deinit();

    try std.testing.expect(resolution.allow);
    try std.testing.expectEqual(@as(usize, 2), resolution.matched_capabilities.len);
    try std.testing.expectEqual(@as(usize, 2), resolution.matched_permissions.len);
}

test "permission resolver denies when no permission allows command" {
    const capability_matches = [_]CapabilityMatch{
        .{ .capability_identifier = "main-desktop", .permissions = &.{"window.default"} },
    };
    const permissions = [_]Permission{
        .{ .identifier = "window.default", .commands = .{ .allow = &.{"window.show"} } },
    };

    var resolution = try PermissionResolver.resolve(
        std.testing.allocator,
        capability_matches[0..],
        permissions[0..],
        "fs.readTextFile",
    );
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_DENIED, resolution.reason.?);
    try std.testing.expectEqual(@as(usize, 0), resolution.permissions.len);
}
