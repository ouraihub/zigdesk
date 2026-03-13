const std = @import("std");

pub const MODULE_NAME = "codegen";

pub const ModuleStage = enum {
    manifest_schema,
};

pub const MODULE_STAGE: ModuleStage = .manifest_schema;

pub const manifest = @import("manifest.zig");
pub const security = @import("security.zig");
pub const resolved = @import("resolved.zig");
pub const typescript = @import("typescript.zig");

pub const Platform = manifest.Platform;
pub const Manifest = manifest.Manifest;
pub const ManifestPatch = manifest.ManifestPatch;
pub const ResolvedManifest = manifest.ResolvedManifest;
pub const BuildConfig = manifest.BuildConfig;
pub const BuildPatch = manifest.BuildPatch;
pub const AppConfig = manifest.AppConfig;
pub const AppPatch = manifest.AppPatch;
pub const WindowConfig = manifest.WindowConfig;
pub const SecurityConfig = manifest.SecurityConfig;
pub const SecurityPatch = manifest.SecurityPatch;
pub const BundleConfig = manifest.BundleConfig;
pub const BundlePatch = manifest.BundlePatch;
pub const ParsedManifest = manifest.ParsedManifest;
pub const ParsedManifestPatch = manifest.ParsedManifestPatch;
pub const parseManifest = manifest.parseManifest;
pub const parseManifestPatch = manifest.parseManifestPatch;
pub const mergeManifest = manifest.mergeManifest;
pub const resolveManifestForPlatform = manifest.resolveManifestForPlatform;
pub const Capability = security.Capability;
pub const Permission = security.Permission;
pub const ScopeRule = security.ScopeRule;
pub const PermissionScopes = security.PermissionScopes;
pub const PermissionCommands = security.PermissionCommands;
pub const ParsedCapability = security.ParsedCapability;
pub const ParsedPermission = security.ParsedPermission;
pub const LoadedCapabilities = security.LoadedCapabilities;
pub const LoadedPermissions = security.LoadedPermissions;
pub const parseCapability = security.parseCapability;
pub const parsePermission = security.parsePermission;
pub const loadCapabilitiesFromDir = security.loadCapabilitiesFromDir;
pub const loadPermissionsFromDir = security.loadPermissionsFromDir;
pub const ResolvedOutputs = resolved.ResolvedOutputs;
pub const generateResolvedOutputs = resolved.generateResolvedOutputs;
pub const writeResolvedOutputs = resolved.writeResolvedOutputs;
pub const generateTypeDefinitions = typescript.generateTypeDefinitions;
pub const writeTypeDefinitions = typescript.writeTypeDefinitions;

test {
    std.testing.refAllDecls(@This());
}

test "codegen exports manifest schema stage" {
    const scopes: PermissionScopes = .{};
    try std.testing.expectEqualStrings("codegen", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .manifest_schema);
    try std.testing.expectEqualStrings("windows", Platform.windows.asText());
    try std.testing.expect(scopes.path == null);
}
