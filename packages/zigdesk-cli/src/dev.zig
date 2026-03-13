const std = @import("std");
const codegen = @import("zigdesk-codegen");
const project = @import("project.zig");

pub const DevReport = struct {
    allocator: std.mem.Allocator,
    generated_dir: []u8,
    types_dir: []u8,
    session_file: []u8,
    dev_url: []u8,

    pub fn deinit(self: *DevReport) void {
        self.allocator.free(self.generated_dir);
        self.allocator.free(self.types_dir);
        self.allocator.free(self.session_file);
        self.allocator.free(self.dev_url);
    }
};

pub fn runDev(allocator: std.mem.Allocator, project_dir: []const u8, writer: anytype) !DevReport {
    var out = writer;
    var loaded = try project.loadProject(allocator, project_dir);
    defer loaded.deinit();

    const dev_url = loaded.resolved_manifest.value.build.devUrl orelse return error.MissingDevUrl;
    _ = try std.Uri.parse(dev_url);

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

    const dev_dir = try project.joinProjectPath(allocator, project_dir, &.{ "target", "zigdesk", "dev" });
    defer allocator.free(dev_dir);
    var dev_handle = try project.ensureProjectDir(dev_dir);
    defer dev_handle.close();

    const before_dev_json = if (loaded.resolved_manifest.value.build.beforeDevCommand) |command|
        try std.fmt.allocPrint(allocator, "\"{s}\"", .{command})
    else
        try allocator.dupe(u8, "null");
    defer allocator.free(before_dev_json);
    const session_json = try std.fmt.allocPrint(allocator,
        \\{{
        \\  "devUrl": "{s}",
        \\  "beforeDevCommand": {s},
        \\  "status": "ready"
        \\}}
    , .{ dev_url, before_dev_json });
    defer allocator.free(session_json);

    try dev_handle.writeFile(.{ .sub_path = "session.json", .data = session_json });

    const session_file = try project.joinProjectPath(allocator, dev_dir, &.{"session.json"});
    errdefer allocator.free(session_file);

    try out.print("[codegen] ok -> {s}\n", .{generated_dir});
    try out.print("[frontend] devUrl={s}\n", .{dev_url});
    if (loaded.resolved_manifest.value.build.beforeDevCommand) |command| {
        try out.print("[frontend] beforeDevCommand={s}\n", .{command});
    }
    try out.print("[host-build] ready -> {s}\n", .{dev_dir});
    try out.writeAll("[host-run] pending -> external launcher wiring is not implemented yet\n");

    return .{
        .allocator = allocator,
        .generated_dir = generated_dir,
        .types_dir = types_dir,
        .session_file = session_file,
        .dev_url = try allocator.dupe(u8, dev_url),
    };
}

test "dev writes session report and generated files" {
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

    var report = try runDev(std.testing.allocator, root, output.writer(std.testing.allocator));
    defer report.deinit();

    try std.testing.expect(project.fileExists(report.session_file));
    try std.testing.expect(std.mem.indexOf(u8, output.items, "[frontend] devUrl=") != null);
}
