const std = @import("std");
const project = @import("project.zig");

pub const DoctorStatus = enum {
    ok,
    warning,
    @"error",
};

pub const DoctorCheck = struct {
    name: []const u8,
    status: DoctorStatus,
    message: []const u8,
};

pub const DoctorReport = struct {
    allocator: std.mem.Allocator,
    checks: std.ArrayListUnmanaged(DoctorCheck) = .empty,

    pub fn init(allocator: std.mem.Allocator) DoctorReport {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *DoctorReport) void {
        self.checks.deinit(self.allocator);
    }

    pub fn add(self: *DoctorReport, check: DoctorCheck) !void {
        try self.checks.append(self.allocator, check);
    }
};

pub fn runDoctor(allocator: std.mem.Allocator, project_dir: []const u8) !DoctorReport {
    var report = DoctorReport.init(allocator);
    errdefer report.deinit();

    try report.add(.{ .name = "zig.version", .status = .ok, .message = @import("builtin").zig_version_string });

    const manifest_path = try std.fs.path.join(allocator, &.{ project_dir, "zigdesk.json" });
    defer allocator.free(manifest_path);
    const manifest_exists = fileExists(manifest_path);
    try report.add(.{
        .name = "project.manifest",
        .status = if (manifest_exists) .ok else .@"error",
        .message = if (manifest_exists) "found zigdesk.json" else "missing zigdesk.json",
    });

    const capabilities_path = try std.fs.path.join(allocator, &.{ project_dir, "capabilities" });
    defer allocator.free(capabilities_path);
    try report.add(.{
        .name = "project.capabilities",
        .status = if (dirExists(capabilities_path)) .ok else .warning,
        .message = if (dirExists(capabilities_path)) "found capabilities directory" else "missing capabilities directory",
    });

    const permissions_path = try std.fs.path.join(allocator, &.{ project_dir, "permissions" });
    defer allocator.free(permissions_path);
    try report.add(.{
        .name = "project.permissions",
        .status = if (dirExists(permissions_path)) .ok else .warning,
        .message = if (dirExists(permissions_path)) "found permissions directory" else "missing permissions directory",
    });

    var loaded = project.loadProject(allocator, project_dir) catch null;
    if (loaded) |*value| {
        defer value.deinit();

        const frontend_dist_path = try project.joinProjectPath(allocator, project_dir, &.{value.resolved_manifest.value.build.frontendDist});
        defer allocator.free(frontend_dist_path);
        const frontend_exists = fileExists(frontend_dist_path) or dirExists(frontend_dist_path);
        try report.add(.{
            .name = "build.frontendDist",
            .status = if (frontend_exists) .ok else .warning,
            .message = if (frontend_exists) "frontendDist path exists" else "frontendDist path does not exist yet",
        });

        const dev_url = value.resolved_manifest.value.build.devUrl;
        try report.add(.{
            .name = "build.devUrl",
            .status = if (dev_url != null) .ok else .warning,
            .message = if (dev_url != null) "devUrl configured" else "devUrl not configured",
        });
    } else {
        try report.add(.{ .name = "project.parse", .status = .warning, .message = "unable to parse manifest for build diagnostics" });
    }

    return report;
}

fn fileExists(path: []const u8) bool {
    if (std.fs.path.isAbsolute(path)) {
        std.fs.accessAbsolute(path, .{}) catch return false;
        return true;
    }
    std.fs.cwd().access(path, .{}) catch return false;
    return true;
}

fn dirExists(path: []const u8) bool {
    if (std.fs.path.isAbsolute(path)) {
        var dir = std.fs.openDirAbsolute(path, .{}) catch return false;
        defer dir.close();
        return true;
    }
    var dir = std.fs.cwd().openDir(path, .{}) catch return false;
    defer dir.close();
    return true;
}

test "doctor reports manifest and security directories" {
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
    try tmp_dir.dir.makeDir("dist");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var report = try runDoctor(std.testing.allocator, root);
    defer report.deinit();

    try std.testing.expect(report.checks.items.len >= 5);
}
