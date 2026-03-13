const std = @import("std");
const project = @import("project.zig");
const build_cmd = @import("build_cmd.zig");
const bundler = @import("zigdesk-bundler");

pub const BundleReport = struct {
    allocator: std.mem.Allocator,
    bundle_dir: []u8,

    pub fn deinit(self: *BundleReport) void {
        self.allocator.free(self.bundle_dir);
    }
};

pub fn runBundle(allocator: std.mem.Allocator, project_dir: []const u8, writer: anytype) !BundleReport {
    var out = writer;
    var build_report = try build_cmd.runBuild(allocator, project_dir, out);
    defer build_report.deinit();

    var loaded = try project.loadProject(allocator, project_dir);
    defer loaded.deinit();

    const bundle_dir = try project.joinProjectPath(allocator, project_dir, &.{ "target", "zigdesk", "bundle", "app" });
    errdefer allocator.free(bundle_dir);

    const resources_source_dir = try project.joinProjectPath(allocator, project_dir, &.{"resources"});
    defer allocator.free(resources_source_dir);
    const sidecars_source_dir = try project.joinProjectPath(allocator, project_dir, &.{"sidecars"});
    defer allocator.free(sidecars_source_dir);

    var bundle_report = try bundler.bundleDir(.{
        .allocator = allocator,
        .build_dir = build_report.build_dir,
        .bundle_dir = bundle_dir,
        .version = loaded.resolved_manifest.value.version,
        .platform = (loaded.resolved_manifest.platform orelse project.currentPlatform()).asText(),
        .arch = @tagName(@import("builtin").cpu.arch),
        .resources_source_dir = if (project.dirExists(resources_source_dir)) resources_source_dir else null,
        .sidecars_source_dir = if (project.dirExists(sidecars_source_dir)) sidecars_source_dir else null,
    });
    defer bundle_report.deinit();

    try out.print("[bundle] wrote {s}\n", .{bundle_dir});

    return .{ .allocator = allocator, .bundle_dir = bundle_dir };
}

test "bundle produces minimal app directory layout" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makeDir("sample");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "sample");
    defer std.testing.allocator.free(root);

    var init_output: std.ArrayListUnmanaged(u8) = .empty;
    defer init_output.deinit(std.testing.allocator);
    try @import("init.zig").runInit(std.testing.allocator, root, .vanilla_ts, init_output.writer(std.testing.allocator));

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(std.testing.allocator);
    var report = try runBundle(std.testing.allocator, root, output.writer(std.testing.allocator));
    defer report.deinit();

    const manifest_file = try project.joinProjectPath(std.testing.allocator, report.bundle_dir, &.{"manifest.json"});
    defer std.testing.allocator.free(manifest_file);
    const host_placeholder = try project.joinProjectPath(std.testing.allocator, report.bundle_dir, &.{ "bin", "app-host-placeholder.txt" });
    defer std.testing.allocator.free(host_placeholder);
    const frontend_file = try project.joinProjectPath(std.testing.allocator, report.bundle_dir, &.{ "frontend", "index.html" });
    defer std.testing.allocator.free(frontend_file);

    try std.testing.expect(project.fileExists(manifest_file));
    try std.testing.expect(project.fileExists(host_placeholder));
    try std.testing.expect(project.fileExists(frontend_file));
}
