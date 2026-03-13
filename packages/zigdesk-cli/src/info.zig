const std = @import("std");
const codegen = @import("zigdesk-codegen");

pub const ProjectSummary = struct {
    allocator: std.mem.Allocator,
    product_name: []const u8,
    identifier: []const u8,
    version: []const u8,
    platform: []const u8,
    window_count: usize,
    capability_count: usize,
    permission_count: usize,

    pub fn deinit(self: *ProjectSummary) void {
        self.allocator.free(self.product_name);
        self.allocator.free(self.identifier);
        self.allocator.free(self.version);
        self.allocator.free(self.platform);
    }
};

pub fn inspectProject(allocator: std.mem.Allocator, project_dir: []const u8) !ProjectSummary {
    const manifest_path = try std.fs.path.join(allocator, &.{ project_dir, "zigdesk.json" });
    defer allocator.free(manifest_path);

    const manifest_source = try readFileAlloc(allocator, manifest_path, 256 * 1024);
    defer allocator.free(manifest_source);

    var parsed_manifest = try codegen.parseManifest(allocator, manifest_source);
    defer parsed_manifest.deinit();

    const capabilities_path = try std.fs.path.join(allocator, &.{ project_dir, "capabilities" });
    defer allocator.free(capabilities_path);
    const permissions_path = try std.fs.path.join(allocator, &.{ project_dir, "permissions" });
    defer allocator.free(permissions_path);

    var loaded_capabilities = codegen.loadCapabilitiesFromDir(allocator, capabilities_path) catch codegen.LoadedCapabilities.init(allocator);
    defer loaded_capabilities.deinit();
    var loaded_permissions = codegen.loadPermissionsFromDir(allocator, permissions_path) catch codegen.LoadedPermissions.init(allocator);
    defer loaded_permissions.deinit();

    return .{
        .allocator = allocator,
        .product_name = try allocator.dupe(u8, parsed_manifest.value.productName),
        .identifier = try allocator.dupe(u8, parsed_manifest.value.identifier),
        .version = try allocator.dupe(u8, parsed_manifest.value.version),
        .platform = try allocator.dupe(u8, "workspace"),
        .window_count = parsed_manifest.value.app.windows.len,
        .capability_count = loaded_capabilities.count(),
        .permission_count = loaded_permissions.count(),
    };
}

fn readFileAlloc(allocator: std.mem.Allocator, path: []const u8, max_bytes: usize) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        const file = try std.fs.openFileAbsolute(path, .{});
        defer file.close();
        return file.readToEndAlloc(allocator, max_bytes);
    }
    return std.fs.cwd().readFileAlloc(allocator, path, max_bytes);
}

test "inspect project summarizes manifest and security files" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "zigdesk.json", .data = 
        \\{
        \\  "productName": "MyApp",
        \\  "identifier": "com.example.myapp",
        \\  "version": "0.1.0",
        \\  "build": { "frontendDist": "./dist" },
        \\  "app": { "windows": [{ "label": "main", "title": "Main" }] }
        \\}
    });
    try tmp_dir.dir.makeDir("capabilities");
    try tmp_dir.dir.makeDir("permissions");
    try tmp_dir.dir.writeFile(.{ .sub_path = "capabilities/main-desktop.json", .data = 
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

    const summary = try inspectProject(std.testing.allocator, root);
    defer {
        var owned = summary;
        owned.deinit();
    }
    try std.testing.expectEqualStrings("MyApp", summary.product_name);
    try std.testing.expectEqual(@as(usize, 1), summary.window_count);
    try std.testing.expectEqual(@as(usize, 1), summary.capability_count);
    try std.testing.expectEqual(@as(usize, 1), summary.permission_count);
}
