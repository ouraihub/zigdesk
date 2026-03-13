const std = @import("std");

pub const MODULE_NAME = "authority";

pub const ModuleStage = enum {
    models_matcher_resolvers,
};

pub const MODULE_STAGE: ModuleStage = .models_matcher_resolvers;

pub const model = @import("model.zig");
pub const matcher = @import("matcher.zig");
pub const resolver = @import("resolver.zig");
pub const scope = @import("scope.zig");
pub const decision = @import("decision.zig");
pub const logger = @import("logger.zig");

pub const Platform = model.Platform;
pub const Capability = model.Capability;
pub const Permission = model.Permission;
pub const ScopeKind = model.ScopeKind;
pub const ScopedArg = model.ScopedArg;
pub const CommandDescriptor = model.CommandDescriptor;
pub const ResolvedScope = model.ResolvedScope;
pub const PermissionResolution = model.PermissionResolution;
pub const ScopeResolution = model.ScopeResolution;
pub const AuthorityContext = model.AuthorityContext;
pub const AuthorityDecision = model.AuthorityDecision;
pub const CapabilityMatch = model.CapabilityMatch;
pub const CapabilityMatcher = matcher.CapabilityMatcher;
pub const PermissionResolver = resolver.PermissionResolver;
pub const ScopeResolver = scope.ScopeResolver;
pub const DecisionEngine = decision.DecisionEngine;
pub const AuthorityLogger = logger.AuthorityLogger;

test {
    std.testing.refAllDecls(@This());
}

test "authority exports model and matcher stage" {
    try std.testing.expectEqualStrings("authority", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .models_matcher_resolvers);
    try std.testing.expectEqualStrings("path", ScopeKind.path.asText());
}
