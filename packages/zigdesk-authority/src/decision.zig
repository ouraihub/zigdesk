const std = @import("std");
const foundation = @import("zigdesk-foundation");
const model = @import("model.zig");
const matcher = @import("matcher.zig");
const resolver = @import("resolver.zig");
const scope = @import("scope.zig");

pub const Capability = model.Capability;
pub const Permission = model.Permission;
pub const AuthorityContext = model.AuthorityContext;
pub const AuthorityDecision = model.AuthorityDecision;
pub const PermissionResolution = model.PermissionResolution;
pub const ScopeResolution = model.ScopeResolution;

pub const DecisionEngine = struct {
    pub fn evaluate(
        allocator: std.mem.Allocator,
        capabilities: []const Capability,
        permissions: []const Permission,
        context: AuthorityContext,
    ) !AuthorityDecision {
        var match_result = try matcher.CapabilityMatcher.match(allocator, capabilities, context);
        defer match_result.deinit();

        if (match_result.isEmpty()) {
            return model.AuthorityDecision.denyDecision(foundation.ErrorCodes.AUTHORITY_DENIED);
        }

        var permission_resolution = try resolver.PermissionResolver.resolve(
            allocator,
            match_result.matches.items,
            permissions,
            context.command_name,
        );
        defer permission_resolution.deinit();

        if (!permission_resolution.allow) {
            return .{
                .allocator = allocator,
                .allow = false,
                .reason = permission_resolution.reason orelse foundation.ErrorCodes.AUTHORITY_DENIED,
                .matched_capabilities = try allocator.dupe([]const u8, match_result.capability_ids.items),
                .matched_permissions = try allocator.dupe([]const u8, permission_resolution.matched_permissions),
            };
        }

        if (context.command_descriptor.scoped_args.len == 0) {
            return takeAllowDecision(allocator, &permission_resolution, null);
        }

        var scope_resolution = try scope.ScopeResolver.resolve(
            allocator,
            permission_resolution.permissions,
            context.command_descriptor,
            context.payload_json,
        );
        defer scope_resolution.deinit();

        if (!scope_resolution.allow) {
            return takeDeniedDecisionWithScope(
                allocator,
                &permission_resolution,
                &scope_resolution,
                scope_resolution.reason orelse foundation.ErrorCodes.AUTHORITY_SCOPE_DENIED,
            );
        }

        return takeAllowDecision(allocator, &permission_resolution, &scope_resolution);
    }
};

fn takeAllowDecision(
    allocator: std.mem.Allocator,
    permission_resolution: *PermissionResolution,
    maybe_scope_resolution: ?*ScopeResolution,
) AuthorityDecision {
    var decision = AuthorityDecision{
        .allocator = allocator,
        .allow = true,
        .matched_capabilities = permission_resolution.matched_capabilities,
        .matched_permissions = permission_resolution.matched_permissions,
    };

    permission_resolution.matched_capabilities = &.{};
    permission_resolution.matched_permissions = &.{};

    if (maybe_scope_resolution) |scope_resolution| {
        decision.resolved_scope = scope_resolution.resolved_scope;
        scope_resolution.resolved_scope = .{};
    }

    return decision;
}

fn takeDeniedDecision(
    allocator: std.mem.Allocator,
    permission_resolution: *PermissionResolution,
    reason: []const u8,
) AuthorityDecision {
    const decision = AuthorityDecision{
        .allocator = allocator,
        .allow = false,
        .reason = reason,
        .matched_capabilities = permission_resolution.matched_capabilities,
        .matched_permissions = permission_resolution.matched_permissions,
    };
    permission_resolution.matched_capabilities = &.{};
    permission_resolution.matched_permissions = &.{};
    return decision;
}

fn takeDeniedDecisionWithScope(
    allocator: std.mem.Allocator,
    permission_resolution: *PermissionResolution,
    scope_resolution: *ScopeResolution,
    reason: []const u8,
) AuthorityDecision {
    var decision = takeDeniedDecision(allocator, permission_resolution, reason);
    decision.resolved_scope = scope_resolution.resolved_scope;
    scope_resolution.resolved_scope = .{};
    return decision;
}

test "decision engine denies when no capability matches" {
    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .command_descriptor = .{ .name = "fs.readTextFile" },
    };

    var decision = try DecisionEngine.evaluate(std.testing.allocator, &.{}, &.{}, context);
    defer decision.deinit();

    try std.testing.expect(!decision.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_DENIED, decision.reason.?);
}

test "decision engine denies when permission does not allow command" {
    const capabilities = [_]Capability{
        .{ .identifier = "main-desktop", .windows = &.{"main"}, .permissions = &.{"window.default"} },
    };
    const permissions = [_]Permission{
        .{ .identifier = "window.default", .commands = .{ .allow = &.{"window.show"} } },
    };
    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .command_descriptor = .{ .name = "fs.readTextFile" },
    };

    var decision = try DecisionEngine.evaluate(std.testing.allocator, capabilities[0..], permissions[0..], context);
    defer decision.deinit();

    try std.testing.expect(!decision.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_DENIED, decision.reason.?);
    try std.testing.expectEqual(@as(usize, 1), decision.matched_capabilities.len);
}

test "decision engine allows command and transfers resolved scope" {
    const capabilities = [_]Capability{
        .{ .identifier = "main-desktop", .windows = &.{"main"}, .permissions = &.{"fs.readWorkspace"} },
    };
    const permissions = [_]Permission{
        .{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{ .path = .{ .allow = &.{"$WORKSPACE/**"}, .deny = &.{"$WORKSPACE/.secret/**"} } },
        },
    };
    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .payload_json = "{\"path\":\"$WORKSPACE/file.md\"}",
        .command_descriptor = .{
            .name = "fs.readTextFile",
            .scoped_args = &.{.{ .name = "path", .kind = .path }},
        },
    };

    var decision = try DecisionEngine.evaluate(std.testing.allocator, capabilities[0..], permissions[0..], context);
    defer decision.deinit();

    try std.testing.expect(decision.allow);
    try std.testing.expectEqualStrings("main-desktop", decision.matched_capabilities[0]);
    try std.testing.expectEqualStrings("fs.readWorkspace", decision.matched_permissions[0]);
    try std.testing.expectEqualStrings("$WORKSPACE/**", decision.resolved_scope.path_allow[0]);
    try std.testing.expectEqualStrings("$WORKSPACE/.secret/**", decision.resolved_scope.path_deny[0]);
}
