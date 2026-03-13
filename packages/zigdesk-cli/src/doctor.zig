const std = @import("std");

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

    try tmp_dir.dir.writeFile(.{ .sub_path = "zigdesk.json", .data = "{}" });
    try tmp_dir.dir.makeDir("capabilities");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var report = try runDoctor(std.testing.allocator, root);
    defer report.deinit();

    try std.testing.expect(report.checks.items.len >= 3);
}
