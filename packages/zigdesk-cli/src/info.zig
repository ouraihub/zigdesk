const std = @import("std");
const project = @import("project.zig");

pub const ProjectSummary = struct {
    allocator: std.mem.Allocator,
    product_name: []const u8,
    identifier: []const u8,
    version: []const u8,
    platform: []const u8,
    window_count: usize,
    capability_count: usize,
    permission_count: usize,
    frontend_dist: []const u8,
    dev_url: ?[]const u8,

    pub fn deinit(self: *ProjectSummary) void {
        self.allocator.free(self.product_name);
        self.allocator.free(self.identifier);
        self.allocator.free(self.version);
        self.allocator.free(self.platform);
        self.allocator.free(self.frontend_dist);
        if (self.dev_url) |value| self.allocator.free(value);
    }
};

pub fn inspectProject(allocator: std.mem.Allocator, project_dir: []const u8) !ProjectSummary {
    var loaded = try project.loadProject(allocator, project_dir);
    defer loaded.deinit();

    return .{
        .allocator = allocator,
        .product_name = try allocator.dupe(u8, loaded.resolved_manifest.value.productName),
        .identifier = try allocator.dupe(u8, loaded.resolved_manifest.value.identifier),
        .version = try allocator.dupe(u8, loaded.resolved_manifest.value.version),
        .platform = try allocator.dupe(u8, (loaded.resolved_manifest.platform orelse project.currentPlatform()).asText()),
        .window_count = loaded.resolved_manifest.value.app.windows.len,
        .capability_count = loaded.loaded_capabilities.count(),
        .permission_count = loaded.loaded_permissions.count(),
        .frontend_dist = try allocator.dupe(u8, loaded.resolved_manifest.value.build.frontendDist),
        .dev_url = if (loaded.resolved_manifest.value.build.devUrl) |value| try allocator.dupe(u8, value) else null,
    };
}

test "inspect project summarizes manifest and security files" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "zigdesk.json", .data = 
        \\{
        \\  "productName": "MyApp",
        \\  "identifier": "com.example.myapp",
        \\  "version": "0.1.0",
        \\  "build": { "frontendDist": "./dist", "devUrl": "http://127.0.0.1:1420" },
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
    try std.testing.expectEqualStrings("./dist", summary.frontend_dist);
    try std.testing.expect(summary.dev_url != null);
    try std.testing.expectEqualStrings("http://127.0.0.1:1420", summary.dev_url.?);
    try std.testing.expectEqual(@as(usize, 1), summary.window_count);
    try std.testing.expectEqual(@as(usize, 1), summary.capability_count);
    try std.testing.expectEqual(@as(usize, 1), summary.permission_count);
}
