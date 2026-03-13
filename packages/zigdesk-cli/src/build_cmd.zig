const std = @import("std");
const codegen = @import("zigdesk-codegen");
const project = @import("project.zig");

pub const BuildReport = struct {
    allocator: std.mem.Allocator,
    generated_dir: []u8,
    types_dir: []u8,
    build_dir: []u8,

    pub fn deinit(self: *BuildReport) void {
        self.allocator.free(self.generated_dir);
        self.allocator.free(self.types_dir);
        self.allocator.free(self.build_dir);
    }
};

pub fn runBuild(allocator: std.mem.Allocator, project_dir: []const u8, writer: anytype) !BuildReport {
    var out = writer;
    var loaded = try project.loadProject(allocator, project_dir);
    defer loaded.deinit();

    var outputs = try codegen.generateResolvedOutputs(
        allocator,
        loaded.resolved_manifest,
        &loaded.loaded_capabilities,
        &loaded.loaded_permissions,
    );
    defer outputs.deinit();

    const generated_dir = try project.joinProjectPath(allocator, project_dir, &.{ ".zigdesk", "generated" });
    errdefer allocator.free(generated_dir);
    try codegen.writeResolvedOutputs(generated_dir, &outputs);

    const types_dir = try project.joinProjectPath(allocator, project_dir, &.{ "src", "generated" });
    errdefer allocator.free(types_dir);
    const types = try codegen.generateTypeDefinitions(allocator);
    defer allocator.free(types);
    try codegen.writeTypeDefinitions(types_dir, types);

    const build_dir = try project.joinProjectPath(allocator, project_dir, &.{ "target", "zigdesk", "build" });
    errdefer allocator.free(build_dir);
    const build_generated_dir = try project.joinProjectPath(allocator, build_dir, &.{"generated"});
    defer allocator.free(build_generated_dir);
    try codegen.writeResolvedOutputs(build_generated_dir, &outputs);

    const build_types_dir = try project.joinProjectPath(allocator, build_dir, &.{"types"});
    defer allocator.free(build_types_dir);
    try codegen.writeTypeDefinitions(build_types_dir, types);

    const frontend_source_dir = try project.joinProjectPath(allocator, project_dir, &.{loaded.resolved_manifest.value.build.frontendDist});
    defer allocator.free(frontend_source_dir);
    const frontend_target_dir = try project.joinProjectPath(allocator, build_dir, &.{"frontend"});
    defer allocator.free(frontend_target_dir);
    if (project.dirExists(frontend_source_dir)) {
        try project.copyDirectoryContents(allocator, frontend_source_dir, frontend_target_dir);
    } else {
        var frontend_dir = try project.ensureProjectDir(frontend_target_dir);
        defer frontend_dir.close();
        try frontend_dir.writeFile(.{ .sub_path = "MISSING_FRONTEND.txt", .data = "frontendDist directory was not found during build" });
    }

    try out.print("[codegen] wrote {s}\n", .{generated_dir});
    try out.print("[types] wrote {s}\n", .{types_dir});
    try out.print("[build] wrote {s}\n", .{build_dir});

    return .{
        .allocator = allocator,
        .generated_dir = generated_dir,
        .types_dir = types_dir,
        .build_dir = build_dir,
    };
}

test "build writes generated outputs and frontend artifacts" {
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

    var report = try runBuild(std.testing.allocator, root, output.writer(std.testing.allocator));
    defer report.deinit();

    const manifest_generated = try project.joinProjectPath(std.testing.allocator, root, &.{ ".zigdesk", "generated", "manifest.resolved.json" });
    defer std.testing.allocator.free(manifest_generated);
    const type_generated = try project.joinProjectPath(std.testing.allocator, root, &.{ "src", "generated", "zigdesk.d.ts" });
    defer std.testing.allocator.free(type_generated);
    const frontend_built = try project.joinProjectPath(std.testing.allocator, root, &.{ "target", "zigdesk", "build", "frontend", "index.html" });
    defer std.testing.allocator.free(frontend_built);

    try std.testing.expect(project.fileExists(manifest_generated));
    try std.testing.expect(project.fileExists(type_generated));
    try std.testing.expect(project.fileExists(frontend_built));
}
