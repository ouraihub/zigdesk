const std = @import("std");
const builtin = @import("builtin");
const codegen = @import("zigdesk-codegen");

pub const Platform = codegen.Platform;
pub const ParsedManifest = codegen.manifest.ParsedManifest;
pub const ParsedManifestPatch = codegen.manifest.ParsedManifestPatch;
pub const LoadedCapabilities = codegen.LoadedCapabilities;
pub const LoadedPermissions = codegen.LoadedPermissions;
pub const ResolvedManifest = codegen.ResolvedManifest;
pub const ResolvedOutputs = codegen.ResolvedOutputs;

pub const LoadedProject = struct {
    allocator: std.mem.Allocator,
    manifest_source: []u8,
    patch_source: ?[]u8 = null,
    parsed_manifest: ParsedManifest,
    parsed_patch: ?ParsedManifestPatch = null,
    loaded_capabilities: LoadedCapabilities,
    loaded_permissions: LoadedPermissions,
    resolved_manifest: ResolvedManifest,

    pub fn deinit(self: *LoadedProject) void {
        self.loaded_permissions.deinit();
        self.loaded_capabilities.deinit();
        if (self.parsed_patch) |*parsed_patch| parsed_patch.deinit();
        self.parsed_manifest.deinit();
        if (self.patch_source) |patch_source| self.allocator.free(patch_source);
        self.allocator.free(self.manifest_source);
    }
};

pub fn currentPlatform() Platform {
    return switch (builtin.os.tag) {
        .windows => .windows,
        .macos => .macos,
        else => .linux,
    };
}

pub fn loadProject(allocator: std.mem.Allocator, project_dir: []const u8) !LoadedProject {
    const manifest_path = try joinProjectPath(allocator, project_dir, &.{"zigdesk.json"});
    defer allocator.free(manifest_path);

    const manifest_source = try readFileAlloc(allocator, manifest_path, 256 * 1024);
    errdefer allocator.free(manifest_source);

    var parsed_manifest = try codegen.parseManifest(allocator, manifest_source);
    errdefer parsed_manifest.deinit();

    const platform = currentPlatform();
    const patch_filename = switch (platform) {
        .windows => "zigdesk.windows.json",
        .macos => "zigdesk.macos.json",
        .linux => "zigdesk.linux.json",
    };
    const patch_path = try joinProjectPath(allocator, project_dir, &.{patch_filename});
    defer allocator.free(patch_path);

    var patch_source: ?[]u8 = null;
    var parsed_patch: ?ParsedManifestPatch = null;
    var manifest_patch: codegen.ManifestPatch = .{};
    if (fileExists(patch_path)) {
        patch_source = try readFileAlloc(allocator, patch_path, 256 * 1024);
        errdefer if (patch_source) |source| allocator.free(source);

        parsed_patch = try codegen.parseManifestPatch(allocator, patch_source.?);
        errdefer if (parsed_patch) |*parsed| parsed.deinit();
        manifest_patch = parsed_patch.?.value;
    }

    const capabilities_path = try joinProjectPath(allocator, project_dir, &.{"capabilities"});
    defer allocator.free(capabilities_path);
    const permissions_path = try joinProjectPath(allocator, project_dir, &.{"permissions"});
    defer allocator.free(permissions_path);

    var loaded_capabilities = if (dirExists(capabilities_path))
        try codegen.loadCapabilitiesFromDir(allocator, capabilities_path)
    else
        codegen.LoadedCapabilities.init(allocator);
    errdefer loaded_capabilities.deinit();

    var loaded_permissions = if (dirExists(permissions_path))
        try codegen.loadPermissionsFromDir(allocator, permissions_path)
    else
        codegen.LoadedPermissions.init(allocator);
    errdefer loaded_permissions.deinit();

    return .{
        .allocator = allocator,
        .manifest_source = manifest_source,
        .patch_source = patch_source,
        .parsed_manifest = parsed_manifest,
        .parsed_patch = parsed_patch,
        .loaded_capabilities = loaded_capabilities,
        .loaded_permissions = loaded_permissions,
        .resolved_manifest = codegen.resolveManifestForPlatform(parsed_manifest.value, manifest_patch, platform),
    };
}

pub fn ensureProjectDir(path: []const u8) !std.fs.Dir {
    if (std.mem.eql(u8, path, ".") or path.len == 0) {
        return std.fs.cwd().openDir(".", .{});
    }

    if (std.fs.path.isAbsolute(path)) {
        const root_and_rest = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(root_and_rest.root, .{});
        defer root_dir.close();
        if (root_and_rest.rest.len > 0) {
            try root_dir.makePath(root_and_rest.rest);
            return root_dir.openDir(root_and_rest.rest, .{});
        }
        return std.fs.openDirAbsolute(root_and_rest.root, .{});
    }

    try std.fs.cwd().makePath(path);
    return std.fs.cwd().openDir(path, .{});
}

pub fn joinProjectPath(allocator: std.mem.Allocator, project_dir: []const u8, segments: []const []const u8) ![]u8 {
    var parts: std.ArrayListUnmanaged([]const u8) = .empty;
    defer parts.deinit(allocator);
    try parts.append(allocator, project_dir);
    for (segments) |segment| try parts.append(allocator, segment);
    return std.fs.path.join(allocator, parts.items);
}

pub fn readFileAlloc(allocator: std.mem.Allocator, path: []const u8, max_bytes: usize) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        const file = try std.fs.openFileAbsolute(path, .{});
        defer file.close();
        return file.readToEndAlloc(allocator, max_bytes);
    }
    return std.fs.cwd().readFileAlloc(allocator, path, max_bytes);
}

pub fn fileExists(path: []const u8) bool {
    if (std.fs.path.isAbsolute(path)) {
        std.fs.accessAbsolute(path, .{}) catch return false;
        return true;
    }
    std.fs.cwd().access(path, .{}) catch return false;
    return true;
}

pub fn dirExists(path: []const u8) bool {
    if (std.fs.path.isAbsolute(path)) {
        var dir = std.fs.openDirAbsolute(path, .{}) catch return false;
        defer dir.close();
        return true;
    }
    var dir = std.fs.cwd().openDir(path, .{}) catch return false;
    defer dir.close();
    return true;
}

pub fn copyDirectoryContents(allocator: std.mem.Allocator, source_path: []const u8, dest_path: []const u8) !void {
    if (!dirExists(source_path)) return error.SourceDirectoryMissing;

    var source_dir = try openDirForPath(source_path, true);
    defer source_dir.close();
    var dest_dir = try ensureProjectDir(dest_path);
    defer dest_dir.close();

    var walker = try source_dir.walk(allocator);
    defer walker.deinit();

    while (try walker.next()) |entry| {
        switch (entry.kind) {
            .directory => try dest_dir.makePath(entry.path),
            .file => {
                const source_file = try source_dir.readFileAlloc(allocator, entry.path, 512 * 1024);
                defer allocator.free(source_file);
                if (std.fs.path.dirname(entry.path)) |parent| {
                    try dest_dir.makePath(parent);
                }
                try dest_dir.writeFile(.{ .sub_path = entry.path, .data = source_file });
            },
            else => {},
        }
    }
}

fn openDirForPath(path: []const u8, ensure_exists: bool) !std.fs.Dir {
    if (std.fs.path.isAbsolute(path)) {
        const root_and_rest = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(root_and_rest.root, .{ .iterate = true });
        defer root_dir.close();

        if (root_and_rest.rest.len == 0) {
            return std.fs.openDirAbsolute(root_and_rest.root, .{ .iterate = true });
        }

        if (ensure_exists) {
            try root_dir.makePath(root_and_rest.rest);
        }
        return root_dir.openDir(root_and_rest.rest, .{ .iterate = true });
    }

    if (ensure_exists) {
        try std.fs.cwd().makePath(path);
    }
    return std.fs.cwd().openDir(path, .{ .iterate = true });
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

test "project helper loads manifest and optional security dirs" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(.{ .sub_path = "zigdesk.json", .data = 
        \\{
        \\  "productName": "MyApp",
        \\  "identifier": "com.example.myapp",
        \\  "version": "0.1.0",
        \\  "build": { "frontendDist": "./dist", "devUrl": "http://localhost:5173" },
        \\  "app": {
        \\    "windows": [{ "label": "main", "title": "Main" }],
        \\    "security": { "capabilities": ["main-desktop"] }
        \\  }
        \\}
    });
    try tmp_dir.dir.makeDir("capabilities");
    try tmp_dir.dir.makeDir("permissions");
    try tmp_dir.dir.writeFile(.{ .sub_path = "capabilities/main.json", .data = 
        \\{
        \\  "identifier": "main-desktop",
        \\  "windows": ["main"],
        \\  "permissions": ["app.default"]
        \\}
    });
    try tmp_dir.dir.writeFile(.{ .sub_path = "permissions/app.default.json", .data = 
        \\{
        \\  "identifier": "app.default",
        \\  "commands": { "allow": ["app.getMetadata"] }
        \\}
    });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var loaded = try loadProject(std.testing.allocator, root);
    defer loaded.deinit();

    try std.testing.expectEqualStrings("MyApp", loaded.resolved_manifest.value.productName);
    try std.testing.expectEqual(@as(usize, 1), loaded.loaded_capabilities.count());
    try std.testing.expectEqual(@as(usize, 1), loaded.loaded_permissions.count());
}
