const std = @import("std");
const core = @import("zigdesk-core");

const commands = @import("../commands/root.zig");
pub const guard = @import("guard.zig");

pub const MODULE_NAME = "workspace";

pub const CommandNames = struct {
    pub const select_root = "workspace.selectRoot";
    pub const get_current = "workspace.getCurrent";
    pub const list_recent = "workspace.listRecent";
};

const command_specs = [_]commands.CommandSpec{
    .{ .name = CommandNames.select_root, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.get_current, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.list_recent, .owner_module = MODULE_NAME },
};

pub const SelectRootRequest = struct {
    rootPath: []const u8,
};

pub const WorkspaceSnapshot = struct {
    rootPath: ?[]const u8,
};

pub const SessionState = struct {
    allocator: std.mem.Allocator,
    current_root_path: ?[]u8 = null,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        if (self.current_root_path) |value| self.allocator.free(value);
        self.current_root_path = null;
    }

    pub fn setCurrentRoot(self: *Self, root_path: []const u8) !void {
        const owned = try self.allocator.dupe(u8, root_path);
        errdefer self.allocator.free(owned);

        if (self.current_root_path) |previous| self.allocator.free(previous);
        self.current_root_path = owned;
    }

    pub fn getCurrentRoot(self: *const Self) ?[]const u8 {
        return self.current_root_path;
    }

    pub fn snapshot(self: *const Self) WorkspaceSnapshot {
        return .{ .rootPath = self.getCurrentRoot() };
    }
};

pub const Module = struct {
    state: SessionState,

    pub fn init() Module {
        return .{ .state = SessionState.init(std.heap.page_allocator) };
    }

    pub fn initWithAllocator(allocator: std.mem.Allocator) Module {
        return .{ .state = SessionState.init(allocator) };
    }

    pub fn deinit(self: *Module) void {
        self.state.deinit();
    }

    pub fn commandSource(self: *const Module) commands.CommandSource {
        _ = self;
        return .{ .module_name = MODULE_NAME, .command_specs = &command_specs };
    }

    pub fn resolveGuardedPath(self: *const Module, allocator: std.mem.Allocator, raw_path: []const u8, policy: guard.PathPolicy) !guard.GuardedPath {
        return guard.resolveWorkspacePath(allocator, self.state.getCurrentRoot(), raw_path, policy);
    }

    pub fn registerCommands(self: *Module, builder: *core.AppBuilder) !void {
        _ = try builder.withCommand(.{
            .descriptor = .{
                .name = CommandNames.select_root,
                .plugin_id = MODULE_NAME,
                .scoped_args = &.{},
            },
            .handler = .{
                .ptr = @ptrCast(self),
                .call = selectRootHandler,
            },
        });

        _ = try builder.withCommand(.{
            .descriptor = .{
                .name = CommandNames.get_current,
                .plugin_id = MODULE_NAME,
                .scoped_args = &.{},
            },
            .handler = .{
                .ptr = @ptrCast(self),
                .call = getCurrentHandler,
            },
        });
    }
};

fn selectRootHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    var parsed = try parseSelectRootRequest(context);
    defer parsed.deinit();

    const canonical_root = try canonicalizeWorkspaceRoot(context.allocator, parsed.value.rootPath);
    defer context.allocator.free(canonical_root);

    try self.state.setCurrentRoot(canonical_root);
    return try snapshotResult(context.allocator, self.state.snapshot());
}

fn getCurrentHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    return try snapshotResult(context.allocator, self.state.snapshot());
}

fn parseSelectRootRequest(context: core.CommandHandlerContext) !std.json.Parsed(SelectRootRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(SelectRootRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn canonicalizeWorkspaceRoot(allocator: std.mem.Allocator, raw_path: []const u8) ![]u8 {
    const trimmed = std.mem.trim(u8, raw_path, " \t\r\n");
    if (trimmed.len == 0) return error.ValueOutOfRange;

    const canonical = try std.fs.cwd().realpathAlloc(allocator, trimmed);
    errdefer allocator.free(canonical);

    var opened = std.fs.openDirAbsolute(canonical, .{}) catch return error.ValueOutOfRange;
    opened.close();

    return canonical;
}

fn snapshotResult(allocator: std.mem.Allocator, snapshot: WorkspaceSnapshot) !core.CommandResult {
    if (snapshot.rootPath) |root_path| {
        const escaped = try jsonEscape(allocator, root_path);
        defer allocator.free(escaped);
        return .{
            .response_json = try std.fmt.allocPrint(allocator, "{{\"rootPath\":\"{s}\"}}", .{escaped}),
            .owned_response_json = true,
        };
    }

    return .{ .response_json = "{\"rootPath\":null}", .owned_response_json = false };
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

test "workspace module exposes command source" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    const source = module.commandSource();
    try std.testing.expectEqualStrings(MODULE_NAME, source.module_name);
    try std.testing.expectEqual(@as(usize, 3), source.command_specs.len);
}

test "workspace session state stores owned root path" {
    var state = SessionState.init(std.testing.allocator);
    defer state.deinit();

    try state.setCurrentRoot("/tmp/alpha");
    try std.testing.expectEqualStrings("/tmp/alpha", state.getCurrentRoot().?);

    try state.setCurrentRoot("/tmp/beta");
    try std.testing.expectEqualStrings("/tmp/beta", state.getCurrentRoot().?);
}

test "workspace getCurrent returns null before selection" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    const result = try getCurrentHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    try std.testing.expectEqualStrings("{\"rootPath\":null}", result.response_json.?);
}

test "workspace selectRoot accepts valid directory and getCurrent returns it" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    const escaped = try jsonEscape(std.testing.allocator, root);
    defer std.testing.allocator.free(escaped);
    const payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"rootPath\":\"{s}\"}}", .{escaped});
    defer std.testing.allocator.free(payload);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    const select_result = try selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = payload });
    defer if (select_result.owned_response_json and select_result.response_json != null) std.testing.allocator.free(select_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, select_result.response_json.?, escaped) != null);

    const current_result = try getCurrentHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (current_result.owned_response_json and current_result.response_json != null) std.testing.allocator.free(current_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, current_result.response_json.?, escaped) != null);
}

test "workspace selectRoot rejects missing payload" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    try std.testing.expectError(error.ValidationFailed, selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator }));
}

test "workspace selectRoot rejects malformed payload" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    try std.testing.expectError(error.ValidationFailed, selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{" }));
}

test "workspace selectRoot rejects empty root path" {
    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    try std.testing.expectError(error.ValueOutOfRange, selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"rootPath\":\"\"}" }));
}

test "workspace selectRoot rejects file path" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "# hello" });

    const file_path = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "note.md");
    defer std.testing.allocator.free(file_path);
    const escaped = try jsonEscape(std.testing.allocator, file_path);
    defer std.testing.allocator.free(escaped);
    const payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"rootPath\":\"{s}\"}}", .{escaped});
    defer std.testing.allocator.free(payload);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    try std.testing.expectError(error.ValueOutOfRange, selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = payload }));
}

test "workspace selectRoot canonicalizes absolute path with dot segments" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("notes");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    const noncanonical = try std.fs.path.join(std.testing.allocator, &.{ root, "notes", ".." });
    defer std.testing.allocator.free(noncanonical);
    const escaped = try jsonEscape(std.testing.allocator, noncanonical);
    defer std.testing.allocator.free(escaped);
    const payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"rootPath\":\"{s}\"}}", .{escaped});
    defer std.testing.allocator.free(payload);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();

    const result = try selectRootHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = payload });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, escaped) == null);
    const canonical_root_escaped = try jsonEscape(std.testing.allocator, root);
    defer std.testing.allocator.free(canonical_root_escaped);
    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, canonical_root_escaped) != null);
}

test "workspace module exposes guarded path helper" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "# note" });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var module = Module.initWithAllocator(std.testing.allocator);
    defer module.deinit();
    try module.state.setCurrentRoot(root);

    var guarded = try module.resolveGuardedPath(std.testing.allocator, "note.md", .{});
    defer guarded.deinit();
    try std.testing.expect(std.mem.indexOf(u8, guarded.absolute_path, "note.md") != null);
}
