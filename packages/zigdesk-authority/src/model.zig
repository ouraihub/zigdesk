const std = @import("std");
const foundation = @import("zigdesk-foundation");
const codegen = @import("zigdesk-codegen");

pub const Platform = codegen.Platform;
pub const Capability = codegen.Capability;
pub const Permission = codegen.Permission;

pub const ScopeKind = enum {
    path,
    url,
    connection,
    storeName,

    pub fn asText(self: ScopeKind) []const u8 {
        return switch (self) {
            .path => "path",
            .url => "url",
            .connection => "connection",
            .storeName => "storeName",
        };
    }
};

pub const ScopedArg = struct {
    name: []const u8,
    kind: ScopeKind,
};

pub const CommandDescriptor = struct {
    name: []const u8,
    plugin_id: ?[]const u8 = null,
    scoped_args: []const ScopedArg = &.{},
};

pub const ResolvedScope = struct {
    path_allow: []const []const u8 = &.{},
    path_deny: []const []const u8 = &.{},
    url_allow: []const []const u8 = &.{},
    url_deny: []const []const u8 = &.{},
    connection_allow: []const []const u8 = &.{},
    connection_deny: []const []const u8 = &.{},
    store_name_allow: []const []const u8 = &.{},
    store_name_deny: []const []const u8 = &.{},

    pub fn deinit(self: *ResolvedScope, allocator: std.mem.Allocator) void {
        allocator.free(self.path_allow);
        allocator.free(self.path_deny);
        allocator.free(self.url_allow);
        allocator.free(self.url_deny);
        allocator.free(self.connection_allow);
        allocator.free(self.connection_deny);
        allocator.free(self.store_name_allow);
        allocator.free(self.store_name_deny);

        self.* = .{};
    }
};

pub const PermissionResolution = struct {
    allocator: std.mem.Allocator,
    allow: bool,
    reason: ?[]const u8 = null,
    matched_capabilities: []const []const u8 = &.{},
    matched_permissions: []const []const u8 = &.{},
    permissions: []const Permission = &.{},

    const Self = @This();

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.matched_capabilities);
        self.allocator.free(self.matched_permissions);
        self.allocator.free(self.permissions);
    }
};

pub const ScopeResolution = struct {
    allocator: std.mem.Allocator,
    allow: bool,
    reason: ?[]const u8 = null,
    resolved_scope: ResolvedScope = .{},

    const Self = @This();

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.resolved_scope.path_allow);
        self.allocator.free(self.resolved_scope.path_deny);
        self.allocator.free(self.resolved_scope.url_allow);
        self.allocator.free(self.resolved_scope.url_deny);
        self.allocator.free(self.resolved_scope.connection_allow);
        self.allocator.free(self.resolved_scope.connection_deny);
        self.allocator.free(self.resolved_scope.store_name_allow);
        self.allocator.free(self.resolved_scope.store_name_deny);
    }
};

pub const AuthorityContext = struct {
    platform: Platform,
    window_label: []const u8,
    webview_label: []const u8,
    origin: []const u8,
    command_name: []const u8,
    payload_json: ?[]const u8 = null,
    command_descriptor: CommandDescriptor,
};

pub const CapabilityMatch = struct {
    capability_identifier: []const u8,
    permissions: []const []const u8,
};

pub const AuthorityDecision = struct {
    allocator: ?std.mem.Allocator = null,
    allow: bool,
    reason: ?[]const u8 = null,
    matched_capabilities: []const []const u8 = &.{},
    matched_permissions: []const []const u8 = &.{},
    resolved_scope: ResolvedScope = .{},

    pub fn deinit(self: *AuthorityDecision) void {
        if (self.allocator) |allocator| {
            allocator.free(self.matched_capabilities);
            allocator.free(self.matched_permissions);
            self.resolved_scope.deinit(allocator);
            self.allocator = null;
        }
    }

    pub fn allowDecision(capabilities: []const []const u8, permissions: []const []const u8) AuthorityDecision {
        return .{
            .allow = true,
            .matched_capabilities = capabilities,
            .matched_permissions = permissions,
        };
    }

    pub fn denyDecision(reason: []const u8) AuthorityDecision {
        return .{
            .allow = false,
            .reason = reason,
        };
    }

    pub fn toAppError(self: AuthorityDecision, message: []const u8) foundation.AppError {
        if (self.allow) {
            return foundation.ErrorMapping.internal(message);
        }

        if (self.reason) |reason| {
            return foundation.ErrorMapping.authorityDenied(message, reason);
        }

        return foundation.ErrorMapping.authorityDenied(message, null);
    }

    pub fn toDetailsJsonAlloc(self: AuthorityDecision, allocator: std.mem.Allocator) ![]u8 {
        var buffer: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buffer.deinit(allocator);

        const writer = buffer.writer(allocator);
        try writer.writeByte('{');
        var first = true;
        try writeStringArrayField(writer, &first, "matchedCapabilities", self.matched_capabilities);
        try writeStringArrayField(writer, &first, "matchedPermissions", self.matched_permissions);
        if (self.reason) |reason| {
            try writeStringField(writer, &first, "reason", reason);
        }
        try beginObjectField(writer, &first, "resolvedScope");
        try writeResolvedScope(writer, self.resolved_scope);
        try writer.writeByte('}');
        return buffer.toOwnedSlice(allocator);
    }
};

fn writeResolvedScope(writer: anytype, resolved_scope: ResolvedScope) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringArrayField(writer, &first, "pathAllow", resolved_scope.path_allow);
    try writeStringArrayField(writer, &first, "pathDeny", resolved_scope.path_deny);
    try writeStringArrayField(writer, &first, "urlAllow", resolved_scope.url_allow);
    try writeStringArrayField(writer, &first, "urlDeny", resolved_scope.url_deny);
    try writeStringArrayField(writer, &first, "connectionAllow", resolved_scope.connection_allow);
    try writeStringArrayField(writer, &first, "connectionDeny", resolved_scope.connection_deny);
    try writeStringArrayField(writer, &first, "storeNameAllow", resolved_scope.store_name_allow);
    try writeStringArrayField(writer, &first, "storeNameDeny", resolved_scope.store_name_deny);
    try writer.writeByte('}');
}

fn writeStringField(writer: anytype, first: *bool, name: []const u8, value: []const u8) !void {
    if (!first.*) try writer.writeByte(',');
    first.* = false;
    try writeJsonString(writer, name);
    try writer.writeByte(':');
    try writeJsonString(writer, value);
}

fn writeStringArrayField(writer: anytype, first: *bool, name: []const u8, values: []const []const u8) !void {
    if (!first.*) try writer.writeByte(',');
    first.* = false;
    try writeJsonString(writer, name);
    try writer.writeByte(':');
    try writer.writeByte('[');
    for (values, 0..) |value, index| {
        if (index != 0) try writer.writeByte(',');
        try writeJsonString(writer, value);
    }
    try writer.writeByte(']');
}

fn beginObjectField(writer: anytype, first: *bool, name: []const u8) !void {
    if (!first.*) try writer.writeByte(',');
    first.* = false;
    try writeJsonString(writer, name);
    try writer.writeByte(':');
}

fn writeJsonString(writer: anytype, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |char| {
        switch (char) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => try writer.writeByte(char),
        }
    }
    try writer.writeByte('"');
}

test "authority context and decision models stay stable" {
    const descriptor = CommandDescriptor{
        .name = "fs.readTextFile",
        .plugin_id = "fs",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    };

    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = descriptor.name,
        .command_descriptor = descriptor,
    };

    try std.testing.expectEqualStrings("main", context.window_label);
    try std.testing.expectEqualStrings("path", context.command_descriptor.scoped_args[0].kind.asText());

    const decision = AuthorityDecision.allowDecision(&.{"main-desktop"}, &.{"fs.readWorkspace"});
    try std.testing.expect(decision.allow);
    try std.testing.expectEqual(@as(usize, 1), decision.matched_capabilities.len);
}

test "permission and scope resolutions own result slices" {
    var permission_resolution = PermissionResolution{
        .allocator = std.testing.allocator,
        .allow = true,
        .matched_capabilities = try std.testing.allocator.dupe([]const u8, &.{"main-desktop"}),
        .matched_permissions = try std.testing.allocator.dupe([]const u8, &.{"fs.readWorkspace"}),
        .permissions = try std.testing.allocator.dupe(Permission, &.{Permission{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
        }}),
    };
    defer permission_resolution.deinit();

    var scope_resolution = ScopeResolution{
        .allocator = std.testing.allocator,
        .allow = true,
        .resolved_scope = .{
            .path_allow = try std.testing.allocator.dupe([]const u8, &.{"$WORKSPACE/**"}),
            .path_deny = try std.testing.allocator.dupe([]const u8, &.{"$WORKSPACE/.secret/**"}),
            .url_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .url_deny = try std.testing.allocator.dupe([]const u8, &.{}),
            .connection_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .connection_deny = try std.testing.allocator.dupe([]const u8, &.{}),
            .store_name_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .store_name_deny = try std.testing.allocator.dupe([]const u8, &.{}),
        },
    };
    defer scope_resolution.deinit();

    try std.testing.expect(permission_resolution.allow);
    try std.testing.expect(scope_resolution.allow);
    try std.testing.expectEqualStrings("$WORKSPACE/**", scope_resolution.resolved_scope.path_allow[0]);
}

test "owned authority decision releases owned slices" {
    var decision = AuthorityDecision{
        .allocator = std.testing.allocator,
        .allow = true,
        .matched_capabilities = try std.testing.allocator.dupe([]const u8, &.{"main-desktop"}),
        .matched_permissions = try std.testing.allocator.dupe([]const u8, &.{"fs.readWorkspace"}),
        .resolved_scope = .{
            .path_allow = try std.testing.allocator.dupe([]const u8, &.{"$WORKSPACE/**"}),
            .path_deny = try std.testing.allocator.dupe([]const u8, &.{"$WORKSPACE/.secret/**"}),
            .url_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .url_deny = try std.testing.allocator.dupe([]const u8, &.{}),
            .connection_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .connection_deny = try std.testing.allocator.dupe([]const u8, &.{}),
            .store_name_allow = try std.testing.allocator.dupe([]const u8, &.{}),
            .store_name_deny = try std.testing.allocator.dupe([]const u8, &.{}),
        },
    };
    decision.deinit();

    try std.testing.expect(decision.allocator == null);
    try std.testing.expectEqual(@as(usize, 0), decision.resolved_scope.path_allow.len);
}
