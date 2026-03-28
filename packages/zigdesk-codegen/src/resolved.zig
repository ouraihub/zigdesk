const std = @import("std");
const foundation = @import("zigdesk-foundation");
const manifest_model = @import("manifest.zig");
const security_model = @import("security.zig");

pub const ValidationReport = foundation.ValidationReport;
pub const ValidationIssue = foundation.ValidationIssue;
pub const AppError = foundation.AppError;
pub const Platform = manifest_model.Platform;
pub const Manifest = manifest_model.Manifest;
pub const ResolvedManifest = manifest_model.ResolvedManifest;
pub const Capability = security_model.Capability;
pub const Permission = security_model.Permission;
pub const LoadedCapabilities = security_model.LoadedCapabilities;
pub const LoadedPermissions = security_model.LoadedPermissions;

pub const ResolvedOutputs = struct {
    allocator: std.mem.Allocator,
    manifest_json: []u8,
    capabilities_json: []u8,
    permissions_json: []u8,
    validation: ValidationReport,

    const Self = @This();

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.manifest_json);
        self.allocator.free(self.capabilities_json);
        self.allocator.free(self.permissions_json);
        self.validation.deinit();
    }

    pub fn isOk(self: *const Self) bool {
        return self.validation.isOk();
    }

    pub fn toAppError(self: *const Self, message: []const u8) AppError {
        if (self.validation.primaryIssue()) |issue| {
            return foundation.ErrorMapping.validationFailed(message, null).withTarget(issue.path);
        }
        return foundation.ErrorMapping.validationFailed(message, null);
    }
};

pub fn generateResolvedOutputs(
    allocator: std.mem.Allocator,
    resolved_manifest: ResolvedManifest,
    loaded_capabilities: *const LoadedCapabilities,
    loaded_permissions: *const LoadedPermissions,
) !ResolvedOutputs {
    var validation = ValidationReport.init(allocator);
    errdefer validation.deinit();

    try appendValidationIssues(&validation, &loaded_capabilities.validation);
    try appendValidationIssues(&validation, &loaded_permissions.validation);
    try validateManifestReferences(
        &validation,
        resolved_manifest.value,
        loaded_capabilities.items.items,
        loaded_permissions.items.items,
    );

    const manifest_json = try renderResolvedManifestJson(allocator, resolved_manifest);
    errdefer allocator.free(manifest_json);
    const capabilities_json = try renderCapabilitiesJson(allocator, loaded_capabilities.items.items);
    errdefer allocator.free(capabilities_json);
    const permissions_json = try renderPermissionsJson(allocator, loaded_permissions.items.items);
    errdefer allocator.free(permissions_json);

    return .{
        .allocator = allocator,
        .manifest_json = manifest_json,
        .capabilities_json = capabilities_json,
        .permissions_json = permissions_json,
        .validation = validation,
    };
}

pub fn writeResolvedOutputs(output_dir: []const u8, outputs: *const ResolvedOutputs) !void {
    var dir = try ensureDirPath(output_dir);
    defer dir.close();
    try dir.writeFile(.{ .sub_path = "manifest.resolved.json", .data = outputs.manifest_json });
    try dir.writeFile(.{ .sub_path = "capabilities.resolved.json", .data = outputs.capabilities_json });
    try dir.writeFile(.{ .sub_path = "permissions.resolved.json", .data = outputs.permissions_json });
}

fn ensureDirPath(path: []const u8) !std.fs.Dir {
    if (std.fs.path.isAbsolute(path)) {
        const split = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(split.root, .{});
        defer root_dir.close();

        if (split.rest.len > 0) {
            try root_dir.makePath(split.rest);
            return root_dir.openDir(split.rest, .{});
        }

        return std.fs.openDirAbsolute(split.root, .{});
    }

    try std.fs.cwd().makePath(path);
    return std.fs.cwd().openDir(path, .{});
}

fn splitAbsolutePath(path: []const u8) !struct { root: []const u8, rest: []const u8 } {
    if (path.len >= 3 and path[1] == ':' and (path[2] == '\\' or path[2] == '/')) {
        return .{
            .root = path[0..3],
            .rest = std.mem.trimLeft(u8, path[3..], "\\/"),
        };
    }
    return error.UnsupportedAbsolutePath;
}

fn appendValidationIssues(target: *ValidationReport, source: *const ValidationReport) !void {
    for (source.issues.items) |issue| {
        try target.addIssue(issue);
    }
}

fn validateManifestReferences(
    report: *ValidationReport,
    manifest: Manifest,
    capabilities: []const Capability,
    permissions: []const Permission,
) !void {
    for (manifest.app.security.capabilities) |capability_id| {
        if (!hasCapability(capabilities, capability_id)) {
            const path = try std.fmt.allocPrint(report.allocator, "app.security.capabilities[{s}]", .{capability_id});
            defer report.allocator.free(path);
            try report.add(
                path,
                "MISSING_CAPABILITY_REFERENCE",
                "manifest references a capability that was not loaded",
                .@"error",
            );
        }
    }

    for (capabilities) |capability| {
        for (capability.permissions) |permission_id| {
            if (!hasPermission(permissions, permission_id)) {
                const path = try std.fmt.allocPrint(report.allocator, "capability.{s}.permissions[{s}]", .{ capability.identifier, permission_id });
                defer report.allocator.free(path);
                try report.add(
                    path,
                    "MISSING_PERMISSION_REFERENCE",
                    "capability references a permission that was not loaded",
                    .@"error",
                );
            }
        }
    }
}

fn hasCapability(capabilities: []const Capability, identifier: []const u8) bool {
    for (capabilities) |capability| {
        if (std.mem.eql(u8, capability.identifier, identifier)) return true;
    }
    return false;
}

fn hasPermission(permissions: []const Permission, identifier: []const u8) bool {
    for (permissions) |permission| {
        if (std.mem.eql(u8, permission.identifier, identifier)) return true;
    }
    return false;
}

fn renderResolvedManifestJson(allocator: std.mem.Allocator, resolved_manifest: ResolvedManifest) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    try writeResolvedManifestJson(buffer.writer(allocator), resolved_manifest);
    return buffer.toOwnedSlice(allocator);
}

fn renderCapabilitiesJson(allocator: std.mem.Allocator, capabilities: []const Capability) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    try writeCapabilitiesJson(buffer.writer(allocator), capabilities);
    return buffer.toOwnedSlice(allocator);
}

fn renderPermissionsJson(allocator: std.mem.Allocator, permissions: []const Permission) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    try writePermissionsJson(buffer.writer(allocator), permissions);
    return buffer.toOwnedSlice(allocator);
}

fn writeResolvedManifestJson(writer: anytype, resolved_manifest: ResolvedManifest) !void {
    try writer.writeByte('{');
    var first = true;
    if (resolved_manifest.platform) |platform| {
        try writeStringField(writer, &first, "platform", platform.asText());
    }
    try beginObjectField(writer, &first, "manifest");
    try writeManifestJson(writer, resolved_manifest.value);
    try writer.writeByte('}');
}

fn writeManifestJson(writer: anytype, manifest: Manifest) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringField(writer, &first, "productName", manifest.productName);
    try writeStringField(writer, &first, "identifier", manifest.identifier);
    try writeStringField(writer, &first, "version", manifest.version);

    try beginObjectField(writer, &first, "build");
    try writeBuildJson(writer, manifest.build);

    try beginObjectField(writer, &first, "app");
    try writeAppJson(writer, manifest.app);

    if (manifest.plugins) |plugins| {
        try beginObjectField(writer, &first, "plugins");
        try writeJsonValue(writer, plugins);
    }
    if (manifest.bundle) |bundle| {
        try beginObjectField(writer, &first, "bundle");
        try writeBundleJson(writer, bundle);
    }

    try writer.writeByte('}');
}

fn writeBuildJson(writer: anytype, build: manifest_model.BuildConfig) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringField(writer, &first, "frontendDist", build.frontendDist);
    if (build.hostBinary) |path| try writeStringField(writer, &first, "hostBinary", path);
    if (build.devUrl) |dev_url| try writeStringField(writer, &first, "devUrl", dev_url);
    if (build.beforeDevCommand) |command| try writeStringField(writer, &first, "beforeDevCommand", command);
    if (build.beforeBuildCommand) |command| try writeStringField(writer, &first, "beforeBuildCommand", command);
    try writer.writeByte('}');
}

fn writeAppJson(writer: anytype, app: manifest_model.AppConfig) !void {
    try writer.writeByte('{');
    var first = true;
    try beginObjectField(writer, &first, "windows");
    try writer.writeByte('[');
    for (app.windows, 0..) |window, index| {
        if (index > 0) try writer.writeByte(',');
        try writeWindowJson(writer, window);
    }
    try writer.writeByte(']');
    try beginObjectField(writer, &first, "security");
    try writeSecurityJson(writer, app.security);
    try writer.writeByte('}');
}

fn writeWindowJson(writer: anytype, window: manifest_model.WindowConfig) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringField(writer, &first, "label", window.label);
    try writeStringField(writer, &first, "title", window.title);
    try writeNumberField(writer, &first, "width", window.width);
    try writeNumberField(writer, &first, "height", window.height);
    try writeBoolField(writer, &first, "resizable", window.resizable);
    try writeBoolField(writer, &first, "visible", window.visible);
    try writer.writeByte('}');
}

fn writeSecurityJson(writer: anytype, security: manifest_model.SecurityConfig) !void {
    try writer.writeByte('{');
    var first = true;
    if (security.csp) |csp| try writeStringField(writer, &first, "csp", csp);
    if (security.headers) |headers| {
        try beginObjectField(writer, &first, "headers");
        try writeJsonValue(writer, headers);
    }
    try beginObjectField(writer, &first, "capabilities");
    try writeStringArray(writer, security.capabilities);
    try writer.writeByte('}');
}

fn writeBundleJson(writer: anytype, bundle: manifest_model.BundleConfig) !void {
    try writer.writeByte('{');
    var first = true;
    try writeBoolField(writer, &first, "active", bundle.active);
    try beginObjectField(writer, &first, "targets");
    try writeStringArray(writer, bundle.targets);
    if (bundle.updater) |updater| {
        try beginObjectField(writer, &first, "updater");
        try writeBundleUpdaterJson(writer, updater);
    }
    try writer.writeByte('}');
}

fn writeBundleUpdaterJson(writer: anytype, updater: manifest_model.BundleUpdaterConfig) !void {
    try writer.writeByte('{');
    var first = true;
    if (updater.url) |url| try writeStringField(writer, &first, "url", url);
    if (updater.signature) |signature| try writeStringField(writer, &first, "signature", signature);
    if (updater.checksum) |checksum| try writeStringField(writer, &first, "checksum", checksum);
    try writer.writeByte('}');
}

fn writeCapabilitiesJson(writer: anytype, capabilities: []const Capability) !void {
    try writer.writeByte('{');
    var first = true;
    try beginObjectField(writer, &first, "items");
    try writer.writeByte('[');
    for (capabilities, 0..) |capability, index| {
        if (index > 0) try writer.writeByte(',');
        try writeCapabilityJson(writer, capability);
    }
    try writer.writeByte(']');
    try writer.writeByte('}');
}

fn writeCapabilityJson(writer: anytype, capability: Capability) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringField(writer, &first, "identifier", capability.identifier);
    try beginObjectField(writer, &first, "windows");
    try writeStringArray(writer, capability.windows);
    try beginObjectField(writer, &first, "platforms");
    try writer.writeByte('[');
    for (capability.platforms, 0..) |platform, index| {
        if (index > 0) try writer.writeByte(',');
        try writeJsonString(writer, platform.asText());
    }
    try writer.writeByte(']');
    try beginObjectField(writer, &first, "origins");
    try writeStringArray(writer, capability.origins);
    try beginObjectField(writer, &first, "permissions");
    try writeStringArray(writer, capability.permissions);
    try writer.writeByte('}');
}

fn writePermissionsJson(writer: anytype, permissions: []const Permission) !void {
    try writer.writeByte('{');
    var first = true;
    try beginObjectField(writer, &first, "items");
    try writer.writeByte('[');
    for (permissions, 0..) |permission, index| {
        if (index > 0) try writer.writeByte(',');
        try writePermissionJson(writer, permission);
    }
    try writer.writeByte(']');
    try writer.writeByte('}');
}

fn writePermissionJson(writer: anytype, permission: Permission) !void {
    try writer.writeByte('{');
    var first = true;
    try writeStringField(writer, &first, "identifier", permission.identifier);
    if (permission.description) |description| {
        try writeStringField(writer, &first, "description", description);
    }
    try beginObjectField(writer, &first, "commands");
    try writer.writeByte('{');
    var commands_first = true;
    try beginObjectField(writer, &commands_first, "allow");
    try writeStringArray(writer, permission.commands.allow);
    try writer.writeByte('}');

    try beginObjectField(writer, &first, "scopes");
    try writePermissionScopesJson(writer, permission.scopes);
    try writer.writeByte('}');
}

fn writePermissionScopesJson(writer: anytype, scopes: security_model.PermissionScopes) !void {
    try writer.writeByte('{');
    var first = true;
    if (scopes.path) |rule| {
        try beginObjectField(writer, &first, "path");
        try writeScopeRuleJson(writer, rule);
    }
    if (scopes.url) |rule| {
        try beginObjectField(writer, &first, "url");
        try writeScopeRuleJson(writer, rule);
    }
    if (scopes.connection) |rule| {
        try beginObjectField(writer, &first, "connection");
        try writeScopeRuleJson(writer, rule);
    }
    if (scopes.storeName) |rule| {
        try beginObjectField(writer, &first, "storeName");
        try writeScopeRuleJson(writer, rule);
    }
    try writer.writeByte('}');
}

fn writeScopeRuleJson(writer: anytype, rule: security_model.ScopeRule) !void {
    try writer.writeByte('{');
    var first = true;
    try beginObjectField(writer, &first, "allow");
    try writeStringArray(writer, rule.allow);
    try beginObjectField(writer, &first, "deny");
    try writeStringArray(writer, rule.deny);
    try writer.writeByte('}');
}

fn writeStringArray(writer: anytype, items: []const []const u8) !void {
    try writer.writeByte('[');
    for (items, 0..) |item, index| {
        if (index > 0) try writer.writeByte(',');
        try writeJsonString(writer, item);
    }
    try writer.writeByte(']');
}

fn writeJsonValue(writer: anytype, value: std.json.Value) !void {
    switch (value) {
        .null => try writer.writeAll("null"),
        .bool => |flag| try writer.writeAll(if (flag) "true" else "false"),
        .integer => |number| try writer.print("{}", .{number}),
        .float => |number| try writer.print("{}", .{number}),
        .string => |text| try writeJsonString(writer, text),
        .array => |array| {
            try writer.writeByte('[');
            for (array.items, 0..) |item, index| {
                if (index > 0) try writer.writeByte(',');
                try writeJsonValue(writer, item);
            }
            try writer.writeByte(']');
        },
        .object => |object| {
            try writer.writeByte('{');
            var iterator = object.iterator();
            var first = true;
            while (iterator.next()) |entry| {
                try beginObjectField(writer, &first, entry.key_ptr.*);
                try writeJsonValue(writer, entry.value_ptr.*);
            }
            try writer.writeByte('}');
        },
        else => try writer.writeAll("null"),
    }
}

fn beginObjectField(writer: anytype, first: *bool, key: []const u8) !void {
    if (!first.*) try writer.writeByte(',');
    first.* = false;
    try writeJsonString(writer, key);
    try writer.writeByte(':');
}

fn writeStringField(writer: anytype, first: *bool, key: []const u8, value: []const u8) !void {
    try beginObjectField(writer, first, key);
    try writeJsonString(writer, value);
}

fn writeBoolField(writer: anytype, first: *bool, key: []const u8, value: bool) !void {
    try beginObjectField(writer, first, key);
    try writer.writeAll(if (value) "true" else "false");
}

fn writeNumberField(writer: anytype, first: *bool, key: []const u8, value: anytype) !void {
    try beginObjectField(writer, first, key);
    try writer.print("{}", .{value});
}

fn writeJsonString(writer: anytype, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |ch| {
        switch (ch) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => {
                if (ch < 32) {
                    try writer.print("\\u00{x:0>2}", .{ch});
                } else {
                    try writer.writeByte(ch);
                }
            },
        }
    }
    try writer.writeByte('"');
}

test "resolved outputs include manifest capabilities and permissions" {
    const manifest = manifest_model.Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{ .frontendDist = "./dist", .hostBinary = "zig-out/bin/my-app-host" },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp" }},
            .security = .{ .capabilities = &.{"main-desktop"} },
        },
    };

    var loaded_capabilities = security_model.LoadedCapabilities.init(std.testing.allocator);
    defer loaded_capabilities.deinit();
    try loaded_capabilities.items.append(std.testing.allocator, .{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .platforms = &.{ .windows, .macos, .linux },
        .origins = &.{"app://local"},
        .permissions = &.{"fs.readWorkspace"},
    });

    var loaded_permissions = security_model.LoadedPermissions.init(std.testing.allocator);
    defer loaded_permissions.deinit();
    try loaded_permissions.items.append(std.testing.allocator, .{
        .identifier = "fs.readWorkspace",
        .commands = .{ .allow = &.{"fs.readTextFile"} },
        .scopes = .{ .path = .{ .allow = &.{"$WORKSPACE/**"} } },
    });

    var outputs = try generateResolvedOutputs(std.testing.allocator, .{
        .value = manifest,
        .platform = .windows,
    }, &loaded_capabilities, &loaded_permissions);
    defer outputs.deinit();

    try std.testing.expect(outputs.isOk());
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"platform\":\"windows\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"hostBinary\":\"zig-out/bin/my-app-host\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.capabilities_json, "main-desktop") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.permissions_json, "fs.readWorkspace") != null);
}

test "resolved outputs render bundle updater metadata when present" {
    const manifest = manifest_model.Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{ .frontendDist = "./dist" },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp" }},
        },
        .bundle = .{
            .active = true,
            .targets = &.{"dir"},
            .updater = .{
                .url = "https://downloads.example.com/MyApp.zip",
                .signature = "manifest-signature",
            },
        },
    };

    var loaded_capabilities = security_model.LoadedCapabilities.init(std.testing.allocator);
    defer loaded_capabilities.deinit();
    var loaded_permissions = security_model.LoadedPermissions.init(std.testing.allocator);
    defer loaded_permissions.deinit();

    var outputs = try generateResolvedOutputs(std.testing.allocator, .{
        .value = manifest,
        .platform = .windows,
    }, &loaded_capabilities, &loaded_permissions);
    defer outputs.deinit();

    try std.testing.expect(outputs.isOk());
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"updater\":{") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"url\":\"https://downloads.example.com/MyApp.zip\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"signature\":\"manifest-signature\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, outputs.manifest_json, "\"checksum\"") == null);
}

test "resolved output validation reports missing references" {
    const manifest = manifest_model.Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{ .frontendDist = "./dist" },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp" }},
            .security = .{ .capabilities = &.{"missing-capability"} },
        },
    };

    var loaded_capabilities = security_model.LoadedCapabilities.init(std.testing.allocator);
    defer loaded_capabilities.deinit();
    try loaded_capabilities.items.append(std.testing.allocator, .{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .permissions = &.{"missing-permission"},
    });

    var loaded_permissions = security_model.LoadedPermissions.init(std.testing.allocator);
    defer loaded_permissions.deinit();

    var outputs = try generateResolvedOutputs(std.testing.allocator, .{
        .value = manifest,
        .platform = .windows,
    }, &loaded_capabilities, &loaded_permissions);
    defer outputs.deinit();

    try std.testing.expect(!outputs.isOk());
    try std.testing.expect(outputs.validation.issueCount() >= 2);
}

test "resolved outputs write generated files to target directory" {
    const manifest = manifest_model.Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{ .frontendDist = "./dist" },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp" }},
            .security = .{ .capabilities = &.{"main-desktop"} },
        },
    };

    var loaded_capabilities = security_model.LoadedCapabilities.init(std.testing.allocator);
    defer loaded_capabilities.deinit();
    try loaded_capabilities.items.append(std.testing.allocator, .{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .permissions = &.{"fs.readWorkspace"},
    });

    var loaded_permissions = security_model.LoadedPermissions.init(std.testing.allocator);
    defer loaded_permissions.deinit();
    try loaded_permissions.items.append(std.testing.allocator, .{
        .identifier = "fs.readWorkspace",
        .commands = .{ .allow = &.{"fs.readTextFile"} },
    });

    var outputs = try generateResolvedOutputs(std.testing.allocator, .{
        .value = manifest,
        .platform = .windows,
    }, &loaded_capabilities, &loaded_permissions);
    defer outputs.deinit();

    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    const generated_dir = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(generated_dir);

    try writeResolvedOutputs(generated_dir, &outputs);

    const manifest_json = try tmp_dir.dir.readFileAlloc(std.testing.allocator, "manifest.resolved.json", 16 * 1024);
    defer std.testing.allocator.free(manifest_json);
    const capabilities_json = try tmp_dir.dir.readFileAlloc(std.testing.allocator, "capabilities.resolved.json", 16 * 1024);
    defer std.testing.allocator.free(capabilities_json);
    const permissions_json = try tmp_dir.dir.readFileAlloc(std.testing.allocator, "permissions.resolved.json", 16 * 1024);
    defer std.testing.allocator.free(permissions_json);

    try std.testing.expect(std.mem.indexOf(u8, manifest_json, "productName") != null);
    try std.testing.expect(std.mem.indexOf(u8, capabilities_json, "main-desktop") != null);
    try std.testing.expect(std.mem.indexOf(u8, permissions_json, "fs.readWorkspace") != null);
}
