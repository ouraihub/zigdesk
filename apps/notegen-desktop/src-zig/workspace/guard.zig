const std = @import("std");

pub const PathPolicy = struct {
    allow_missing_target: bool = false,
    allow_directory: bool = false,
    require_markdown: bool = true,
};

pub const GuardedPath = struct {
    allocator: std.mem.Allocator,
    workspace_root: []u8,
    absolute_path: []u8,

    const Self = @This();

    pub fn deinit(self: *Self) void {
        self.allocator.free(self.workspace_root);
        self.allocator.free(self.absolute_path);
    }
};

pub fn resolveWorkspacePath(allocator: std.mem.Allocator, workspace_root: ?[]const u8, raw_path: []const u8, policy: PathPolicy) !GuardedPath {
    const root = workspace_root orelse return error.MissingWorkspaceSelection;
    const trimmed = std.mem.trim(u8, raw_path, " \t\r\n");
    if (trimmed.len == 0) return error.ValueOutOfRange;

    const owned_root = try allocator.dupe(u8, root);
    errdefer allocator.free(owned_root);

    const candidate = if (std.fs.path.isAbsolute(trimmed))
        try allocator.dupe(u8, trimmed)
    else
        try std.fs.path.join(allocator, &.{ root, trimmed });
    defer allocator.free(candidate);

    const resolved_target = try resolveTargetPath(allocator, candidate, policy.allow_missing_target);
    errdefer allocator.free(resolved_target);

    if (!isWithinWorkspaceBoundary(owned_root, resolved_target)) return error.ValueOutOfRange;

    try enforcePathPolicy(resolved_target, policy);

    return .{
        .allocator = allocator,
        .workspace_root = owned_root,
        .absolute_path = resolved_target,
    };
}

fn resolveTargetPath(allocator: std.mem.Allocator, candidate: []const u8, allow_missing_target: bool) ![]u8 {
    return std.fs.cwd().realpathAlloc(allocator, candidate) catch |err| switch (err) {
        error.FileNotFound => if (allow_missing_target)
            try resolveMissingTargetPath(allocator, candidate)
        else
            error.ValueOutOfRange,
        else => err,
    };
}

fn resolveMissingTargetPath(allocator: std.mem.Allocator, candidate: []const u8) ![]u8 {
    const parent = std.fs.path.dirname(candidate) orelse return error.ValueOutOfRange;
    const basename = std.fs.path.basename(candidate);
    if (basename.len == 0) return error.ValueOutOfRange;

    const canonical_parent = try std.fs.cwd().realpathAlloc(allocator, parent);
    defer allocator.free(canonical_parent);
    return std.fs.path.join(allocator, &.{ canonical_parent, basename });
}

fn enforcePathPolicy(path: []const u8, policy: PathPolicy) !void {
    if (!policy.allow_directory) {
        var dir = std.fs.cwd().openDir(path, .{}) catch null;
        if (dir) |*opened| {
            opened.close();
            return error.ValueOutOfRange;
        }
    }

    if (policy.require_markdown and !hasMarkdownExtension(path)) {
        return error.ValueOutOfRange;
    }
}

fn hasMarkdownExtension(path: []const u8) bool {
    const extension = std.fs.path.extension(path);
    return std.ascii.eqlIgnoreCase(extension, ".md");
}

fn isWithinWorkspaceBoundary(workspace_root: []const u8, absolute_path: []const u8) bool {
    const normalized_root = comparablePathSlice(workspace_root);
    const normalized_path = comparablePathSlice(absolute_path);

    if (std.ascii.eqlIgnoreCase(normalized_root, normalized_path)) return true;
    if (normalized_path.len <= normalized_root.len) return false;
    if (!startsWithPathIgnoreCase(normalized_path, normalized_root)) return false;

    const boundary_char = normalized_path[normalized_root.len];
    return boundary_char == '/' or boundary_char == '\\';
}

fn comparablePathSlice(path: []const u8) []const u8 {
    const start: usize = if (std.mem.startsWith(u8, path, "\\\\?\\")) 4 else 0;
    var end = path.len;
    while (end > start and (path[end - 1] == '/' or path[end - 1] == '\\')) : (end -= 1) {}
    return path[start..end];
}

fn startsWithPathIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (haystack.len < needle.len) return false;
    return std.ascii.eqlIgnoreCase(haystack[0..needle.len], needle);
}

test "guard accepts markdown file inside workspace" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("notes");
    try tmp_dir.dir.writeFile(.{ .sub_path = "notes/hello.md", .data = "# hello" });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var guarded = try resolveWorkspacePath(std.testing.allocator, root, "notes/hello.md", .{});
    defer guarded.deinit();
    try std.testing.expect(std.mem.indexOf(u8, guarded.absolute_path, "hello.md") != null);
}

test "guard rejects when workspace is missing" {
    try std.testing.expectError(error.MissingWorkspaceSelection, resolveWorkspacePath(std.testing.allocator, null, "note.md", .{}));
}

test "guard rejects path escaping workspace via dot segments" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("workspace");
    try tmp_dir.dir.writeFile(.{ .sub_path = "outside.md", .data = "# outside" });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "workspace");
    defer std.testing.allocator.free(root);

    try std.testing.expectError(error.ValueOutOfRange, resolveWorkspacePath(std.testing.allocator, root, "../outside.md", .{}));
}

test "guard rejects non markdown file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("notes");
    try tmp_dir.dir.writeFile(.{ .sub_path = "notes/data.txt", .data = "hello" });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    try std.testing.expectError(error.ValueOutOfRange, resolveWorkspacePath(std.testing.allocator, root, "notes/data.txt", .{}));
}

test "guard allows missing markdown target when policy permits" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("notes");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var guarded = try resolveWorkspacePath(std.testing.allocator, root, "notes/new-note.md", .{ .allow_missing_target = true });
    defer guarded.deinit();
    try std.testing.expect(std.mem.indexOf(u8, guarded.absolute_path, "new-note.md") != null);
}

test "guard rejects workspace sibling boundary" {
    try std.testing.expect(!isWithinWorkspaceBoundary("C:/workspace", "C:/workspace-other/file.md"));
}
