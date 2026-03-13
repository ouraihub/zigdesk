const std = @import("std");
const core = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");
const common = @import("common.zig");

const path_scoped_args = [_]core.ScopedArg{.{ .name = "path", .kind = .path }};
const fs_commands = [_]core.PluginCommand{
    .{ .descriptor = .{ .name = "fs.readTextFile", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = readTextFile } },
    .{ .descriptor = .{ .name = "fs.readBinaryFile", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = readBinaryFile } },
    .{ .descriptor = .{ .name = "fs.writeTextFile", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = writeTextFile } },
    .{ .descriptor = .{ .name = "fs.writeBinaryFile", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = writeBinaryFile } },
    .{ .descriptor = .{ .name = "fs.readDir", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = readDir } },
    .{ .descriptor = .{ .name = "fs.createDir", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = createDir } },
    .{ .descriptor = .{ .name = "fs.removeFile", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = removeFile } },
    .{ .descriptor = .{ .name = "fs.exists", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = exists } },
    .{ .descriptor = .{ .name = "fs.stat", .plugin_id = "fs", .scoped_args = path_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = statPath } },
};
const fs_permissions = [_]codegen.Permission{
    .{ .identifier = "fs.readWorkspace", .commands = .{ .allow = &.{ "fs.readTextFile", "fs.readBinaryFile", "fs.readDir", "fs.exists", "fs.stat" } } },
    .{ .identifier = "fs.writeWorkspace", .commands = .{ .allow = &.{ "fs.writeTextFile", "fs.writeBinaryFile", "fs.createDir", "fs.removeFile" } } },
    .{ .identifier = "fs.readAppData", .commands = .{ .allow = &.{ "fs.readTextFile", "fs.readBinaryFile", "fs.readDir", "fs.exists", "fs.stat" } } },
    .{ .identifier = "fs.writeAppData", .commands = .{ .allow = &.{ "fs.writeTextFile", "fs.writeBinaryFile", "fs.createDir", "fs.removeFile" } } },
};

pub fn createFsPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "fs",
            .version = "0.1.0",
            .commands = fs_commands[0..],
            .permissions = fs_permissions[0..],
        },
    };
}

const PathPayload = struct { path: []const u8 };
const WriteTextPayload = struct { path: []const u8, text: []const u8 };
const WriteBinaryPayload = struct { path: []const u8, bytesHex: []const u8 };

fn parsePayload(comptime T: type, context: core.CommandHandlerContext) !std.json.Parsed(T) {
    const payload = context.payload_json orelse return error.MissingPayload;
    return std.json.parseFromSlice(T, context.allocator, payload, .{});
}

fn readTextFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    const content = try common.readFileAlloc(context.allocator, parsed.value.path, 1024 * 1024);
    defer context.allocator.free(content);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"text\":\"{s}\"}}", .{content}), .owned_response_json = true };
}

fn readBinaryFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    const bytes = try common.readFileAlloc(context.allocator, parsed.value.path, 1024 * 1024);
    defer context.allocator.free(bytes);
    const hex = try common.encodeHex(context.allocator, bytes);
    defer context.allocator.free(hex);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"bytesHex\":\"{s}\"}}", .{hex}), .owned_response_json = true };
}

fn writeTextFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(WriteTextPayload, context);
    defer parsed.deinit();
    try common.writeFile(parsed.value.path, parsed.value.text);
    return .{};
}

fn writeBinaryFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(WriteBinaryPayload, context);
    defer parsed.deinit();
    const bytes = try common.decodeHex(context.allocator, parsed.value.bytesHex);
    defer context.allocator.free(bytes);
    try common.writeFile(parsed.value.path, bytes);
    return .{};
}

fn readDir(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    var dir = try common.openDirForIterate(parsed.value.path);
    defer dir.close();

    var iter = dir.iterate();
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(context.allocator);
    const writer = buffer.writer(context.allocator);
    try writer.writeByte('[');
    var first = true;
    while (try iter.next()) |entry| {
        if (!first) try writer.writeByte(',');
        first = false;
        try writer.print("{{\"name\":\"{s}\",\"kind\":\"{s}\"}}", .{ entry.name, @tagName(entry.kind) });
    }
    try writer.writeByte(']');
    return .{ .response_json = try buffer.toOwnedSlice(context.allocator), .owned_response_json = true };
}

fn createDir(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    try common.makePath(parsed.value.path);
    return .{};
}

fn removeFile(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    try common.deletePath(parsed.value.path);
    return .{};
}

fn exists(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    const does_exist = common.fileExists(parsed.value.path) or common.dirExists(parsed.value.path);
    return .{ .response_json = if (does_exist) "{\"exists\":true}" else "{\"exists\":false}" };
}

fn statPath(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(PathPayload, context);
    defer parsed.deinit();
    if (common.dirExists(parsed.value.path)) {
        return .{ .response_json = "{\"kind\":\"directory\"}", .owned_response_json = false };
    }
    const stat = if (std.fs.path.isAbsolute(parsed.value.path)) blk: {
        const file = try std.fs.openFileAbsolute(parsed.value.path, .{});
        defer file.close();
        break :blk try file.stat();
    } else blk: {
        const file = try std.fs.cwd().openFile(parsed.value.path, .{});
        defer file.close();
        break :blk try file.stat();
    };
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"kind\":\"file\",\"size\":{d}}}", .{stat.size}), .owned_response_json = true };
}

test "fs plugin read/write/exists/stat path flow works" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    const file_path = try std.fs.path.join(std.testing.allocator, &.{ root, "note.txt" });
    defer std.testing.allocator.free(file_path);
    const escaped_path = try jsonEscape(std.testing.allocator, file_path);
    defer std.testing.allocator.free(escaped_path);

    const write_payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"path\":\"{s}\",\"text\":\"hello\"}}", .{escaped_path});
    defer std.testing.allocator.free(write_payload);
    _ = try writeTextFile(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .payload_json = write_payload });

    const read_payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"path\":\"{s}\"}}", .{escaped_path});
    defer std.testing.allocator.free(read_payload);
    const read_result = try readTextFile(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .payload_json = read_payload });
    defer if (read_result.owned_response_json and read_result.response_json != null) std.testing.allocator.free(read_result.response_json.?);

    const exists_payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"path\":\"{s}\"}}", .{escaped_path});
    defer std.testing.allocator.free(exists_payload);
    const exists_result = try exists(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .payload_json = exists_payload });

    const stat_payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"path\":\"{s}\"}}", .{escaped_path});
    defer std.testing.allocator.free(stat_payload);
    const stat_result = try statPath(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .payload_json = stat_payload });
    defer if (stat_result.owned_response_json and stat_result.response_json != null) std.testing.allocator.free(stat_result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, read_result.response_json.?, "hello") != null);
    try std.testing.expect(std.mem.indexOf(u8, exists_result.response_json.?, "true") != null);
    try std.testing.expect(std.mem.indexOf(u8, stat_result.response_json.?, "\"kind\":\"file\"") != null);
}

fn jsonEscape(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    const out = try allocator.dupe(u8, input);
    for (out) |*ch| {
        _ = ch;
    }
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);
    for (input) |ch| {
        switch (ch) {
            '\\' => try writer.writeAll("\\\\"),
            '"' => try writer.writeAll("\\\""),
            else => try writer.writeByte(ch),
        }
    }
    allocator.free(out);
    return buffer.toOwnedSlice(allocator);
}
