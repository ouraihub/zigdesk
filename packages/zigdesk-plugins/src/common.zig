const std = @import("std");

pub fn splitAbsolutePath(path: []const u8) !struct { root: []const u8, rest: []const u8 } {
    if (path.len >= 3 and path[1] == ':' and (path[2] == '\\' or path[2] == '/')) {
        return .{
            .root = path[0..3],
            .rest = std.mem.trimLeft(u8, path[3..], "\\/"),
        };
    }
    return error.UnsupportedAbsolutePath;
}

pub fn readFileAlloc(allocator: std.mem.Allocator, path: []const u8, max_bytes: usize) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        const file = try std.fs.openFileAbsolute(path, .{});
        defer file.close();
        return file.readToEndAlloc(allocator, max_bytes);
    }

    return std.fs.cwd().readFileAlloc(allocator, path, max_bytes);
}

pub fn writeFile(path: []const u8, data: []const u8) !void {
    if (std.fs.path.isAbsolute(path)) {
        const split = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(split.root, .{});
        defer root_dir.close();

        if (std.fs.path.dirname(split.rest)) |parent| {
            try root_dir.makePath(parent);
        }
        try root_dir.writeFile(.{ .sub_path = split.rest, .data = data });
        return;
    }

    if (std.fs.path.dirname(path)) |parent| {
        try std.fs.cwd().makePath(parent);
    }
    try std.fs.cwd().writeFile(.{ .sub_path = path, .data = data });
}

pub fn writeFileAtomic(path: []const u8, data: []const u8) !void {
    if (std.fs.path.isAbsolute(path)) {
        const parent = std.fs.path.dirname(path) orelse return error.ValueOutOfRange;
        const basename = std.fs.path.basename(path);
        var parent_dir = try std.fs.openDirAbsolute(parent, .{});
        defer parent_dir.close();
        return writeFileAtomicInDir(&parent_dir, basename, data);
    }

    if (std.fs.path.dirname(path)) |parent| {
        try std.fs.cwd().makePath(parent);
    }
    const basename = std.fs.path.basename(path);
    const parent_path = std.fs.path.dirname(path) orelse ".";
    var parent_dir = try std.fs.cwd().openDir(parent_path, .{});
    defer parent_dir.close();
    return writeFileAtomicInDir(&parent_dir, basename, data);
}

pub fn makePath(path: []const u8) !void {
    if (std.fs.path.isAbsolute(path)) {
        const split = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(split.root, .{});
        defer root_dir.close();
        if (split.rest.len > 0) {
            try root_dir.makePath(split.rest);
        }
        return;
    }
    try std.fs.cwd().makePath(path);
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

pub fn deletePath(path: []const u8) !void {
    if (std.fs.path.isAbsolute(path)) {
        const split = try splitAbsolutePath(path);
        var root_dir = try std.fs.openDirAbsolute(split.root, .{});
        defer root_dir.close();
        root_dir.deleteFile(split.rest) catch |err| switch (err) {
            error.IsDir => try root_dir.deleteTree(split.rest),
            else => return err,
        };
        return;
    }

    std.fs.cwd().deleteFile(path) catch |err| switch (err) {
        error.IsDir => try std.fs.cwd().deleteTree(path),
        else => return err,
    };
}

pub fn openDirForIterate(path: []const u8) !std.fs.Dir {
    if (std.fs.path.isAbsolute(path)) {
        return std.fs.openDirAbsolute(path, .{ .iterate = true });
    }
    return std.fs.cwd().openDir(path, .{ .iterate = true });
}

pub fn encodeHex(allocator: std.mem.Allocator, bytes: []const u8) ![]u8 {
    var out = try allocator.alloc(u8, bytes.len * 2);
    const alphabet = "0123456789abcdef";
    for (bytes, 0..) |byte, index| {
        out[index * 2] = alphabet[byte >> 4];
        out[index * 2 + 1] = alphabet[byte & 0x0f];
    }
    return out;
}

pub fn jsonEscape(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);

    for (input) |ch| {
        switch (ch) {
            '\\' => try writer.writeAll("\\\\"),
            '"' => try writer.writeAll("\\\""),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => try writer.writeByte(ch),
        }
    }

    return buffer.toOwnedSlice(allocator);
}

pub fn decodeHex(allocator: std.mem.Allocator, hex: []const u8) ![]u8 {
    if (hex.len % 2 != 0) return error.InvalidHex;
    var out = try allocator.alloc(u8, hex.len / 2);
    errdefer allocator.free(out);

    var i: usize = 0;
    while (i < hex.len) : (i += 2) {
        const hi = try fromHex(hex[i]);
        const lo = try fromHex(hex[i + 1]);
        out[i / 2] = (hi << 4) | lo;
    }
    return out;
}

fn fromHex(ch: u8) !u8 {
    return switch (ch) {
        '0'...'9' => ch - '0',
        'a'...'f' => ch - 'a' + 10,
        'A'...'F' => ch - 'A' + 10,
        else => error.InvalidHex,
    };
}

fn writeFileAtomicInDir(parent_dir: *std.fs.Dir, basename: []const u8, data: []const u8) !void {
    const tmp_name = try std.fmt.allocPrint(std.heap.page_allocator, ".{s}.tmp", .{basename});
    defer std.heap.page_allocator.free(tmp_name);

    parent_dir.deleteFile(tmp_name) catch {};

    const file = try parent_dir.createFile(tmp_name, .{ .truncate = true });
    defer file.close();
    try file.writeAll(data);

    parent_dir.rename(tmp_name, basename) catch |err| switch (err) {
        error.PathAlreadyExists => {
            try parent_dir.deleteFile(basename);
            try parent_dir.rename(tmp_name, basename);
        },
        else => return err,
    };
}
