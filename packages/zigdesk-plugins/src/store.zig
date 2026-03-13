const std = @import("std");
const core = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");
const common = @import("common.zig");

const store_scoped_args = [_]core.ScopedArg{.{ .name = "storeName", .kind = .storeName }};
const store_commands = [_]core.PluginCommand{
    .{ .descriptor = .{ .name = "store.get", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = getValue } },
    .{ .descriptor = .{ .name = "store.set", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = setValue } },
    .{ .descriptor = .{ .name = "store.delete", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = deleteValue } },
    .{ .descriptor = .{ .name = "store.clear", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = clearStore } },
    .{ .descriptor = .{ .name = "store.save", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = saveStore } },
    .{ .descriptor = .{ .name = "store.load", .plugin_id = "store", .scoped_args = store_scoped_args[0..] }, .handler = .{ .ptr = @ptrFromInt(1), .call = loadStore } },
};
const store_permissions = [_]codegen.Permission{
    .{ .identifier = "store.default", .commands = .{ .allow = &.{ "store.get", "store.set", "store.delete", "store.clear", "store.save", "store.load" } } },
    .{ .identifier = "store.readOnly", .commands = .{ .allow = &.{ "store.get", "store.load" } } },
};

pub fn createStorePlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "store",
            .version = "0.1.0",
            .commands = store_commands[0..],
            .permissions = store_permissions[0..],
        },
    };
}

const StoreFile = struct {
    allocator: std.mem.Allocator,
    entries: std.StringHashMapUnmanaged([]u8) = .empty,

    fn init(allocator: std.mem.Allocator) StoreFile {
        return .{ .allocator = allocator };
    }

    fn deinit(self: *StoreFile) void {
        var it = self.entries.iterator();
        while (it.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.entries.deinit(self.allocator);
    }
};

const StorePathPayload = struct { storeName: []const u8 };
const StoreGetPayload = struct { storeName: []const u8, key: []const u8 };
const StoreSetPayload = struct { storeName: []const u8, key: []const u8, value_json: []const u8 };

fn storeBaseDir(context: core.CommandHandlerContext) ![]const u8 {
    const state = context.state orelse return ".zigdesk/store";
    const value = (try state.get([]const u8, "plugin.store.base_dir")) orelse return ".zigdesk/store";
    return value.*;
}

fn storeFilePath(allocator: std.mem.Allocator, base_dir: []const u8, store_name: []const u8) ![]u8 {
    const filename = try std.fmt.allocPrint(allocator, "{s}.json", .{store_name});
    defer allocator.free(filename);
    return std.fs.path.join(allocator, &.{ base_dir, filename });
}

fn loadStoreFile(allocator: std.mem.Allocator, file_path: []const u8) !StoreFile {
    var store = StoreFile.init(allocator);
    errdefer store.deinit();
    if (!common.fileExists(file_path)) return store;

    const bytes = try common.readFileAlloc(allocator, file_path, 512 * 1024);
    defer allocator.free(bytes);
    if (bytes.len == 0) return store;

    var parsed = try std.json.parseFromSlice(std.json.Value, allocator, bytes, .{});
    defer parsed.deinit();
    if (parsed.value != .object) return store;

    var it = parsed.value.object.iterator();
    while (it.next()) |entry| {
        const value_json = try stringifyJsonValue(allocator, entry.value_ptr.*);
        try store.entries.put(allocator, try allocator.dupe(u8, entry.key_ptr.*), value_json);
    }
    return store;
}

fn saveStoreFile(file_path: []const u8, store: *StoreFile) !void {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    defer buffer.deinit(store.allocator);
    const writer = buffer.writer(store.allocator);
    try writer.writeByte('{');
    var first = true;
    var it = store.entries.iterator();
    while (it.next()) |entry| {
        if (!first) try writer.writeByte(',');
        first = false;
        try writeJsonString(writer, entry.key_ptr.*);
        try writer.writeByte(':');
        try writer.writeAll(entry.value_ptr.*);
    }
    try writer.writeByte('}');
    try common.writeFileAtomic(file_path, buffer.items);
}

fn getValue(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StoreGetPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const base_dir = try storeBaseDir(context);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    var store = try loadStoreFile(context.allocator, file_path);
    defer store.deinit();
    const value = store.entries.get(parsed.value.key) orelse "null";
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"value\":{s}}}", .{value}), .owned_response_json = true };
}

fn setValue(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StoreSetPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    var parsed_value = try std.json.parseFromSlice(std.json.Value, context.allocator, parsed.value.value_json, .{});
    defer parsed_value.deinit();
    const canonical_value_json = try stringifyJsonValue(context.allocator, parsed_value.value);
    defer context.allocator.free(canonical_value_json);
    const base_dir = try storeBaseDir(context);
    try common.makePath(base_dir);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    var store = try loadStoreFile(context.allocator, file_path);
    defer store.deinit();
    if (store.entries.get(parsed.value.key)) |existing| {
        context.allocator.free(existing);
    }
    try store.entries.put(context.allocator, try context.allocator.dupe(u8, parsed.value.key), try context.allocator.dupe(u8, canonical_value_json));
    try saveStoreFile(file_path, &store);
    return .{};
}

fn deleteValue(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StoreGetPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const base_dir = try storeBaseDir(context);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    var store = try loadStoreFile(context.allocator, file_path);
    defer store.deinit();
    if (store.entries.fetchRemove(parsed.value.key)) |removed| {
        context.allocator.free(removed.key);
        context.allocator.free(removed.value);
    }
    try saveStoreFile(file_path, &store);
    return .{};
}

fn clearStore(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StorePathPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const base_dir = try storeBaseDir(context);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    try common.writeFile(file_path, "{}");
    return .{};
}

fn saveStore(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StorePathPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const base_dir = try storeBaseDir(context);
    try common.makePath(base_dir);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    if (!common.fileExists(file_path)) try common.writeFile(file_path, "{}");
    return .{};
}

fn loadStore(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try std.json.parseFromSlice(StorePathPayload, context.allocator, context.payload_json orelse return error.MissingPayload, .{});
    defer parsed.deinit();
    const base_dir = try storeBaseDir(context);
    const file_path = try storeFilePath(context.allocator, base_dir, parsed.value.storeName);
    defer context.allocator.free(file_path);
    if (!common.fileExists(file_path)) {
        return .{ .response_json = "{}", .owned_response_json = false };
    }
    const bytes = try common.readFileAlloc(context.allocator, file_path, 512 * 1024);
    return .{ .response_json = bytes, .owned_response_json = true };
}

fn stringifyJsonValue(allocator: std.mem.Allocator, value: std.json.Value) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    try writeJsonValue(buffer.writer(allocator), value);
    return buffer.toOwnedSlice(allocator);
}

fn writeJsonValue(writer: anytype, value: std.json.Value) !void {
    switch (value) {
        .null => try writer.writeAll("null"),
        .bool => |flag| try writer.writeAll(if (flag) "true" else "false"),
        .integer => |number| try writer.print("{}", .{number}),
        .float => |number| try writer.print("{}", .{number}),
        .string => |text| try writeJsonString(writer, text),
        .array => |array| {
            try writer.writeByte('[');
            for (array.items, 0..) |item, index| {
                if (index > 0) try writer.writeByte(',');
                try writeJsonValue(writer, item);
            }
            try writer.writeByte(']');
        },
        .object => |object| {
            try writer.writeByte('{');
            var it = object.iterator();
            var first = true;
            while (it.next()) |entry| {
                if (!first) try writer.writeByte(',');
                first = false;
                try writeJsonString(writer, entry.key_ptr.*);
                try writer.writeByte(':');
                try writeJsonValue(writer, entry.value_ptr.*);
            }
            try writer.writeByte('}');
        },
        else => try writer.writeAll("null"),
    }
}

fn writeJsonString(writer: anytype, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |char| {
        switch (char) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => try writer.writeByte(char),
        }
    }
    try writer.writeByte('"');
}

test "store plugin set get delete clear load flow works" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    _ = try setValue(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\",\"key\":\"theme\",\"value_json\":\"\\\"dark\\\"\"}" });
    const get_result = try getValue(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\",\"key\":\"theme\"}" });
    defer if (get_result.owned_response_json and get_result.response_json != null) std.testing.allocator.free(get_result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, get_result.response_json.?, "dark") != null);

    _ = try deleteValue(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\",\"key\":\"theme\"}" });
    const after_delete = try loadStore(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\"}" });
    defer if (after_delete.owned_response_json and after_delete.response_json != null) std.testing.allocator.free(after_delete.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, after_delete.response_json.?, "theme") == null);

    _ = try clearStore(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\"}" });
    const after_clear = try loadStore(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\"}" });
    defer if (after_clear.owned_response_json and after_clear.response_json != null) std.testing.allocator.free(after_clear.response_json.?);
    try std.testing.expectEqualStrings("{}", after_clear.response_json.?);
}

test "store plugin preserves escaped keys and string values" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    _ = try setValue(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\",\"key\":\"theme\\\"quote\",\"value_json\":\"\\\"line1\\\\nline2\\\\\\\\tail\\\"\"}" });
    const load_result = try loadStore(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"storeName\":\"settings\"}" });
    defer if (load_result.owned_response_json and load_result.response_json != null) std.testing.allocator.free(load_result.response_json.?);

    var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, load_result.response_json.?, .{});
    defer parsed.deinit();
    try std.testing.expect(parsed.value == .object);
    const stored_value = parsed.value.object.get("theme\"quote") orelse return error.ExpectedKeyNotFound;
    try std.testing.expect(stored_value == .string);
    try std.testing.expectEqualStrings("line1\nline2\\tail", stored_value.string);
}
