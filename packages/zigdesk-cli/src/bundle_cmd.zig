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
    const platform = loaded.resolved_manifest.platform orelse project.currentPlatform();

    const bundle_dir = try project.joinProjectPath(allocator, project_dir, &.{ "target", "zigdesk", "bundle", "app" });
    errdefer allocator.free(bundle_dir);

    const resources_source_dir = try project.joinProjectPath(allocator, project_dir, &.{"resources"});
    defer allocator.free(resources_source_dir);
    const sidecars_source_dir = try project.joinProjectPath(allocator, project_dir, &.{"sidecars"});
    defer allocator.free(sidecars_source_dir);
    const host_artifact_source_path = try resolveHostArtifactSourcePath(
        allocator,
        project_dir,
        loaded.resolved_manifest.value.build.hostBinary,
        platform,
    );
    defer if (host_artifact_source_path) |value| allocator.free(value);

    var bundle_report = try bundler.bundleDir(.{
        .allocator = allocator,
        .build_dir = build_report.build_dir,
        .bundle_dir = bundle_dir,
        .version = loaded.resolved_manifest.value.version,
        .platform = platform.asText(),
        .arch = @tagName(@import("builtin").cpu.arch),
        .resources_source_dir = if (project.dirExists(resources_source_dir)) resources_source_dir else null,
        .sidecars_source_dir = if (project.dirExists(sidecars_source_dir)) sidecars_source_dir else null,
        .host_artifact_source_path = host_artifact_source_path,
        .updater = if (loaded.resolved_manifest.value.bundle) |bundle|
            if (bundle.updater) |updater|
                .{
                    .url = updater.url,
                    .signature = updater.signature,
                    .checksum = updater.checksum,
                }
            else
                .{}
        else
            .{},
    });
    defer bundle_report.deinit();

    try out.print("[bundle] wrote {s}\n", .{bundle_dir});
    if (host_artifact_source_path) |value| {
        if (project.fileExists(value)) {
            try out.print("[bundle] host-artifact={s}\n", .{value});
        } else {
            try out.print("[bundle] host-artifact-missing={s}\n", .{value});
        }
    }

    return .{ .allocator = allocator, .bundle_dir = bundle_dir };
}

fn resolveHostArtifactSourcePath(
    allocator: std.mem.Allocator,
    project_dir: []const u8,
    manifest_host_binary: ?[]const u8,
    platform: project.Platform,
) !?[]u8 {
    if (manifest_host_binary) |manifest_path| {
        return try resolveManifestHostBinaryPath(allocator, project_dir, manifest_path);
    }
    return resolveKnownHostArtifact(allocator, project_dir, platform);
}

fn resolveManifestHostBinaryPath(allocator: std.mem.Allocator, project_dir: []const u8, manifest_path: []const u8) ![]u8 {
    if (std.fs.path.isAbsolute(manifest_path)) {
        return allocator.dupe(u8, manifest_path);
    }
    return project.joinProjectPath(allocator, project_dir, &.{manifest_path});
}

fn resolveKnownHostArtifact(allocator: std.mem.Allocator, project_dir: []const u8, platform: project.Platform) !?[]u8 {
    const absolute_project_dir = try std.fs.cwd().realpathAlloc(allocator, project_dir);
    defer allocator.free(absolute_project_dir);

    const normalized_project_dir = try normalizePathForMatch(allocator, absolute_project_dir);
    defer allocator.free(normalized_project_dir);

    if (pathMatchesProjectSuffix(normalized_project_dir, "apps/notegen-desktop")) {
        const workspace_root = try findWorkspaceRoot(allocator, absolute_project_dir);
        defer allocator.free(workspace_root);
        const binary_name = switch (platform) {
            .windows => "notegen-desktop-prototype.exe",
            else => "notegen-desktop-prototype",
        };
        return try std.fs.path.join(allocator, &.{ workspace_root, "zig-out", "bin", binary_name });
    }

    return null;
}

fn normalizePathForMatch(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    const normalized = try allocator.dupe(u8, path);
    for (normalized) |*byte| {
        if (byte.* == '\\') byte.* = '/';
    }
    return normalized;
}

fn pathMatchesProjectSuffix(normalized_path: []const u8, suffix: []const u8) bool {
    const trimmed_path = std.mem.trimRight(u8, normalized_path, "/");
    if (std.mem.eql(u8, trimmed_path, suffix)) return true;
    if (!std.mem.endsWith(u8, trimmed_path, suffix)) return false;
    if (trimmed_path.len == suffix.len) return true;
    return trimmed_path[trimmed_path.len - suffix.len - 1] == '/';
}

fn findWorkspaceRoot(allocator: std.mem.Allocator, absolute_project_dir: []const u8) ![]u8 {
    var current = try allocator.dupe(u8, absolute_project_dir);
    errdefer allocator.free(current);

    while (true) {
        const build_file = try std.fs.path.join(allocator, &.{ current, "build.zig" });
        const has_build_file = project.fileExists(build_file);
        allocator.free(build_file);
        if (has_build_file) return current;

        const parent = std.fs.path.dirname(current) orelse break;
        if (std.mem.eql(u8, parent, current)) break;

        const next = try allocator.dupe(u8, parent);
        allocator.free(current);
        current = next;
    }

    allocator.free(current);
    return error.KnownHostArtifactWorkspaceRootNotFound;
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

test "bundle command applies manifest updater metadata with per-field fallback" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makeDir("sample");
    try tmp_dir.dir.makePath("sample/dist");

    try tmp_dir.dir.writeFile(.{ .sub_path = "sample/dist/index.html", .data = "<div>hello</div>" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "sample/zigdesk.json", .data =
        \\{
        \\  "productName": "MyApp",
        \\  "identifier": "com.example.myapp",
        \\  "version": "0.1.0",
        \\  "build": { "frontendDist": "dist" },
        \\  "app": {
        \\    "windows": [{ "label": "main", "title": "Main" }]
        \\  },
        \\  "bundle": {
        \\    "updater": {
        \\      "signature": "manifest-signature"
        \\    }
        \\  }
        \\}
    });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "sample");
    defer std.testing.allocator.free(root);

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(std.testing.allocator);
    var report = try runBundle(std.testing.allocator, root, output.writer(std.testing.allocator));
    defer report.deinit();

    const updater_file = try project.joinProjectPath(std.testing.allocator, report.bundle_dir, &.{"updater.json"});
    defer std.testing.allocator.free(updater_file);
    const updater_json = try project.readFileAlloc(std.testing.allocator, updater_file, 16 * 1024);
    defer std.testing.allocator.free(updater_json);

    try std.testing.expect(std.mem.indexOf(u8, updater_json, "\"signature\":\"manifest-signature\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, updater_json, "\"url\":\"https://example.com/download/app.zip\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, updater_json, "\"checksum\":\"placeholder-checksum\"") != null);
}

test "bundle command resolves known notegen host artifact path" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.makePath("apps/notegen-desktop");
    try tmp_dir.dir.makePath("zig-out/bin");
    try tmp_dir.dir.writeFile(.{ .sub_path = "build.zig", .data = "pub fn build(_: *anyopaque) void {}\n" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "zig-out/bin/notegen-desktop-prototype.exe", .data = "binary" });

    const project_root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "apps/notegen-desktop");
    defer std.testing.allocator.free(project_root);

    const host_artifact = try resolveHostArtifactSourcePath(std.testing.allocator, project_root, null, .windows);
    defer if (host_artifact) |value| std.testing.allocator.free(value);

    try std.testing.expect(host_artifact != null);
    try std.testing.expect(project.fileExists(host_artifact.?));
    try std.testing.expect(std.mem.endsWith(u8, host_artifact.?, "zig-out\\bin\\notegen-desktop-prototype.exe"));
}

test "bundle command resolves manifest host binary relative to project dir" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.makePath("apps/notegen-desktop");
    const project_root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "apps/notegen-desktop");
    defer std.testing.allocator.free(project_root);

    const host_artifact = try resolveHostArtifactSourcePath(std.testing.allocator, project_root, "dist/custom-host.exe", .windows);
    defer if (host_artifact) |value| std.testing.allocator.free(value);

    const expected = try project.joinProjectPath(std.testing.allocator, project_root, &.{"dist/custom-host.exe"});
    defer std.testing.allocator.free(expected);

    try std.testing.expect(host_artifact != null);
    try std.testing.expectEqualStrings(expected, host_artifact.?);
}

test "bundle command does not fallback when manifest host binary is missing" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.makePath("apps/notegen-desktop");
    try tmp_dir.dir.makePath("zig-out/bin");
    try tmp_dir.dir.writeFile(.{ .sub_path = "build.zig", .data = "pub fn build(_: *anyopaque) void {}\n" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "zig-out/bin/notegen-desktop-prototype.exe", .data = "binary" });

    const project_root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "apps/notegen-desktop");
    defer std.testing.allocator.free(project_root);

    const host_artifact = try resolveHostArtifactSourcePath(std.testing.allocator, project_root, "dist/missing-host.exe", .windows);
    defer if (host_artifact) |value| std.testing.allocator.free(value);

    const expected = try project.joinProjectPath(std.testing.allocator, project_root, &.{"dist/missing-host.exe"});
    defer std.testing.allocator.free(expected);

    try std.testing.expect(host_artifact != null);
    try std.testing.expectEqualStrings(expected, host_artifact.?);
    try std.testing.expect(!project.fileExists(host_artifact.?));
}
