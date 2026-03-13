const std = @import("std");
const core = @import("zigdesk-core");

const commands = @import("../commands/root.zig");
const workspace = @import("../workspace/root.zig");

pub const MODULE_NAME = "settings";
pub const STORE_FILE_NAME = "app-settings.json";
pub const DEFAULT_STORE_BASE_DIR = ".zigdesk/store";
pub const MAX_RECENT_WORKSPACES = 10;

pub const CommandNames = struct {
    pub const get = "settings.get";
    pub const set = "settings.set";
};

const command_specs = [_]commands.CommandSpec{
    .{ .name = CommandNames.get, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.set, .owner_module = MODULE_NAME },
};

pub const SettingsSetRequest = struct {
    theme: ?[]const u8 = null,
    recentWorkspaces: []const []const u8 = &.{},
};

pub const SettingsSnapshot = struct {
    allocator: std.mem.Allocator,
    theme: ?[]u8 = null,
    recent_workspaces: std.ArrayListUnmanaged([]u8) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        if (self.theme) |value| self.allocator.free(value);
        self.theme = null;
        for (self.recent_workspaces.items) |value| self.allocator.free(value);
        self.recent_workspaces.deinit(self.allocator);
    }

    pub fn clone(self: *const Self, allocator: std.mem.Allocator) !Self {
        var cloned = Self.init(allocator);
        errdefer cloned.deinit();

        if (self.theme) |theme| {
            cloned.theme = try allocator.dupe(u8, theme);
        }
        for (self.recent_workspaces.items) |item| {
            try cloned.recent_workspaces.append(allocator, try allocator.dupe(u8, item));
        }

        return cloned;
    }
};

pub const Module = struct {
    allocator: std.mem.Allocator,

    pub fn init() Module {
        return .{ .allocator = std.heap.page_allocator };
    }

    pub fn initWithAllocator(allocator: std.mem.Allocator) Module {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Module) void {
        _ = self;
    }

    pub fn commandSource(self: *const Module) commands.CommandSource {
        _ = self;
        return .{ .module_name = MODULE_NAME, .command_specs = &command_specs };
    }

    pub fn registerCommands(self: *Module, builder: *core.AppBuilder) !void {
        _ = try builder.withCommand(.{
            .descriptor = .{
                .name = CommandNames.get,
                .plugin_id = MODULE_NAME,
                .scoped_args = &.{},
            },
            .handler = .{ .ptr = @ptrCast(self), .call = getHandler },
        });

        _ = try builder.withCommand(.{
            .descriptor = .{
                .name = CommandNames.set,
                .plugin_id = MODULE_NAME,
                .scoped_args = &.{},
            },
            .handler = .{ .ptr = @ptrCast(self), .call = setHandler },
        });
    }
};

fn getHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    _ = self;

    var snapshot = try loadSnapshot(context.allocator, context);
    defer snapshot.deinit();
    return encodeSnapshot(context.allocator, &snapshot);
}

fn setHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    _ = self;

    var request = try parseSetRequest(context);
    defer request.deinit();

    var snapshot = try validateRequest(context.allocator, request.value);
    defer snapshot.deinit();

    const store_path = try settingsFilePath(context.allocator, context);
    defer context.allocator.free(store_path);

    const store_base_dir = try settingsBaseDir(context.allocator, context);
    defer context.allocator.free(store_base_dir);
    try std.fs.cwd().makePath(store_base_dir);
    try saveSnapshotFile(store_path, &snapshot);

    return encodeSnapshot(context.allocator, &snapshot);
}

fn parseSetRequest(context: core.CommandHandlerContext) !std.json.Parsed(SettingsSetRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(SettingsSetRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn validateRequest(allocator: std.mem.Allocator, request: SettingsSetRequest) !SettingsSnapshot {
    var snapshot = SettingsSnapshot.init(allocator);
    errdefer snapshot.deinit();

    if (request.theme) |theme| {
        if (!isAllowedTheme(theme)) return error.ValueOutOfRange;
        snapshot.theme = try allocator.dupe(u8, theme);
    }

    if (request.recentWorkspaces.len > MAX_RECENT_WORKSPACES) return error.ValueOutOfRange;

    for (request.recentWorkspaces) |item| {
        const trimmed = std.mem.trim(u8, item, " \t\r\n");
        if (trimmed.len == 0) return error.ValueOutOfRange;

        const escaped = try canonicalOrKeep(allocator, trimmed);
        defer allocator.free(escaped);

        if (!containsString(snapshot.recent_workspaces.items, escaped)) {
            try snapshot.recent_workspaces.append(allocator, try allocator.dupe(u8, escaped));
        }
    }

    return snapshot;
}

fn loadSnapshot(allocator: std.mem.Allocator, context: core.CommandHandlerContext) !SettingsSnapshot {
    const file_path = try settingsFilePath(allocator, context);
    defer allocator.free(file_path);

    if (!fileExists(file_path)) {
        return SettingsSnapshot.init(allocator);
    }

    const bytes = try readFileAlloc(file_path, allocator, 512 * 1024);
    defer allocator.free(bytes);
    if (bytes.len == 0) return SettingsSnapshot.init(allocator);

    var parsed = std.json.parseFromSlice(SettingsSetRequest, allocator, bytes, .{}) catch |err| switch (err) {
        error.UnknownField => return error.ConfigParseFailed,
        else => return error.ConfigParseFailed,
    };
    defer parsed.deinit();

    return validateRequest(allocator, parsed.value) catch error.ConfigParseFailed;
}

fn saveSnapshotFile(file_path: []const u8, snapshot: *const SettingsSnapshot) !void {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    defer buffer.deinit(snapshot.allocator);

    const writer = buffer.writer(snapshot.allocator);
    try writer.writeByte('{');
    try writer.writeAll("\"theme\":");
    if (snapshot.theme) |theme| {
        const escaped_theme = try workspace.jsonEscape(snapshot.allocator, theme);
        defer snapshot.allocator.free(escaped_theme);
        try writer.print("\"{s}\"", .{escaped_theme});
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"recentWorkspaces\":[");
    for (snapshot.recent_workspaces.items, 0..) |item, index| {
        if (index > 0) try writer.writeByte(',');
        const escaped = try workspace.jsonEscape(snapshot.allocator, item);
        defer snapshot.allocator.free(escaped);
        try writer.print("\"{s}\"", .{escaped});
    }
    try writer.writeAll("]}");

    try writeFile(file_path, buffer.items);
}

fn encodeSnapshot(allocator: std.mem.Allocator, snapshot: *const SettingsSnapshot) !core.CommandResult {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);

    try writer.writeByte('{');
    try writer.writeAll("\"theme\":");
    if (snapshot.theme) |theme| {
        const escaped_theme = try workspace.jsonEscape(allocator, theme);
        defer allocator.free(escaped_theme);
        try writer.print("\"{s}\"", .{escaped_theme});
    } else {
        try writer.writeAll("null");
    }
    try writer.writeAll(",\"recentWorkspaces\":[");
    for (snapshot.recent_workspaces.items, 0..) |item, index| {
        if (index > 0) try writer.writeByte(',');
        const escaped = try workspace.jsonEscape(allocator, item);
        defer allocator.free(escaped);
        try writer.print("\"{s}\"", .{escaped});
    }
    try writer.writeAll("]}");

    return .{ .response_json = try buffer.toOwnedSlice(allocator), .owned_response_json = true };
}

fn settingsBaseDir(allocator: std.mem.Allocator, context: core.CommandHandlerContext) ![]u8 {
    if (context.state) |state| {
        if (try state.get([]const u8, "plugin.store.base_dir")) |value| {
            return allocator.dupe(u8, value.*);
        }
    }
    return allocator.dupe(u8, DEFAULT_STORE_BASE_DIR);
}

fn settingsFilePath(allocator: std.mem.Allocator, context: core.CommandHandlerContext) ![]u8 {
    const base_dir = try settingsBaseDir(allocator, context);
    defer allocator.free(base_dir);
    return std.fs.path.join(allocator, &.{ base_dir, STORE_FILE_NAME });
}

fn isAllowedTheme(theme: []const u8) bool {
    return std.mem.eql(u8, theme, "light") or std.mem.eql(u8, theme, "dark") or std.mem.eql(u8, theme, "system");
}

fn containsString(values: []const []u8, candidate: []const u8) bool {
    for (values) |item| {
        if (std.mem.eql(u8, item, candidate)) return true;
    }
    return false;
}

fn canonicalOrKeep(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        return allocator.dupe(u8, path);
    }

    return std.fs.cwd().realpathAlloc(allocator, path) catch allocator.dupe(u8, path);
}

fn fileExists(path: []const u8) bool {
    const file = if (std.fs.path.isAbsolute(path))
        std.fs.openFileAbsolute(path, .{})
    else
        std.fs.cwd().openFile(path, .{});

    if (file) |handle| {
        handle.close();
        return true;
    } else |_| {
        return false;
    }
}

fn readFileAlloc(path: []const u8, allocator: std.mem.Allocator, max_bytes: usize) ![]u8 {
    if (std.fs.path.isAbsolute(path)) {
        const file = try std.fs.openFileAbsolute(path, .{});
        defer file.close();
        return file.readToEndAlloc(allocator, max_bytes);
    }

    const file = try std.fs.cwd().openFile(path, .{});
    defer file.close();
    return file.readToEndAlloc(allocator, max_bytes);
}

fn writeFile(path: []const u8, bytes: []const u8) !void {
    if (std.fs.path.isAbsolute(path)) {
        const file = try std.fs.createFileAbsolute(path, .{ .truncate = true });
        defer file.close();
        try file.writeAll(bytes);
        return;
    }

    const file = try std.fs.cwd().createFile(path, .{ .truncate = true });
    defer file.close();
    try file.writeAll(bytes);
}

test "settings module exposes command source" {
    const module = Module.init();
    const source = module.commandSource();
    try std.testing.expectEqualStrings(MODULE_NAME, source.module_name);
    try std.testing.expectEqual(@as(usize, 2), source.command_specs.len);
}

test "settings get returns defaults when file is missing" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    const result = try getHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .state = &state });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);
    try std.testing.expectEqualStrings("{\"theme\":null,\"recentWorkspaces\":[]}", result.response_json.?);
}

test "settings set then get persists snapshot" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    const payload = "{\"theme\":\"dark\",\"recentWorkspaces\":[\"notes\",\"wiki\"]}";
    const set_result = try setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = payload });
    defer if (set_result.owned_response_json and set_result.response_json != null) std.testing.allocator.free(set_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, set_result.response_json.?, "dark") != null);

    const get_result = try getHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .state = &state });
    defer if (get_result.owned_response_json and get_result.response_json != null) std.testing.allocator.free(get_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, get_result.response_json.?, "dark") != null);
    try std.testing.expect(std.mem.indexOf(u8, get_result.response_json.?, "notes") != null);
}

test "settings set writes app settings file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    const set_result = try setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = "{\"theme\":\"light\",\"recentWorkspaces\":[]}" });
    defer if (set_result.owned_response_json and set_result.response_json != null) std.testing.allocator.free(set_result.response_json.?);

    const file_path = try std.fs.path.join(std.testing.allocator, &.{ root, STORE_FILE_NAME });
    defer std.testing.allocator.free(file_path);
    const bytes = try readFileAlloc(file_path, std.testing.allocator, 1024 * 1024);
    defer std.testing.allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"theme\":\"light\"") != null);
}

test "settings set rejects malformed payload" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.ValidationFailed, setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{" }));
}

test "settings set rejects unknown field" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.UnknownField, setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"theme\":\"light\",\"unknown\":true}" }));
}

test "settings set rejects invalid theme" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.ValueOutOfRange, setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"theme\":\"solarized\",\"recentWorkspaces\":[]}" }));
}

test "settings set rejects blank recent workspace" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.ValueOutOfRange, setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"theme\":\"system\",\"recentWorkspaces\":[\"\"]}" }));
}

test "settings set rejects too many recent workspaces" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.ValueOutOfRange, setHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"theme\":null,\"recentWorkspaces\":[\"1\",\"2\",\"3\",\"4\",\"5\",\"6\",\"7\",\"8\",\"9\",\"10\",\"11\"]}" }));
}

test "settings get reports config parse failure for malformed file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    const file_path = try std.fs.path.join(std.testing.allocator, &.{ root, STORE_FILE_NAME });
    defer std.testing.allocator.free(file_path);
    try writeFile(file_path, "{bad json}");

    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();
    try state.putValue([]const u8, "plugin.store.base_dir", root);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try std.testing.expectError(error.ConfigParseFailed, getHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .state = &state }));
}
