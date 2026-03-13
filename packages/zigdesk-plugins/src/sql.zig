const std = @import("std");
const core = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");
const common = @import("common.zig");

const connection_scoped_args = [_]core.ScopedArg{.{ .name = "connection", .kind = .connection }};
const sql_commands = [_]core.PluginCommand{
    cmd("sql.open", open, connection_scoped_args[0..]),
    cmd("sql.close", close, connection_scoped_args[0..]),
    cmd("sql.query", query, connection_scoped_args[0..]),
    cmd("sql.execute", execute, connection_scoped_args[0..]),
};
const sql_permissions = [_]codegen.Permission{
    .{ .identifier = "sql.default", .commands = .{ .allow = &.{ "sql.open", "sql.close", "sql.query", "sql.execute" } } },
    .{ .identifier = "sql.readOnly", .commands = .{ .allow = &.{"sql.query"} } },
};

const ConnectionPayload = struct { connection: []const u8 };
const QueryPayload = struct { connection: []const u8, query: []const u8 };
const ExecutePayload = struct { connection: []const u8, statement: []const u8 };

const ConnectionState = struct {
    open: bool = false,
    last_query: ?[]u8 = null,
    last_execute: ?[]u8 = null,

    fn deinit(self: *ConnectionState, allocator: std.mem.Allocator) void {
        if (self.last_query) |value| allocator.free(value);
        if (self.last_execute) |value| allocator.free(value);
    }
};

const SqlMockState = struct {
    allocator: std.mem.Allocator,
    connections: std.StringHashMapUnmanaged(ConnectionState) = .empty,

    fn init(allocator: std.mem.Allocator) SqlMockState {
        return .{ .allocator = allocator };
    }

    fn deinit(self: *SqlMockState) void {
        var it = self.connections.iterator();
        while (it.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            entry.value_ptr.deinit(self.allocator);
        }
        self.connections.deinit(self.allocator);
    }
};

pub fn createSqlPlugin() core.PluginRegistration {
    return .{
        .descriptor = .{
            .id = "sql",
            .version = "0.1.0",
            .commands = sql_commands[0..],
            .permissions = sql_permissions[0..],
        },
    };
}

fn cmd(name: []const u8, call_fn: anytype, scoped_args: []const core.ScopedArg) core.PluginCommand {
    return .{
        .descriptor = .{ .name = name, .plugin_id = "sql", .scoped_args = scoped_args },
        .handler = .{ .ptr = @ptrFromInt(1), .call = call_fn },
    };
}

fn ensureState(context: core.CommandHandlerContext) !*SqlMockState {
    const state_container = context.state orelse return error.MissingStateContainer;
    if (try state_container.get(SqlMockState, "plugin.sql.mock")) |state| {
        return state;
    }

    const owned = try context.allocator.create(SqlMockState);
    owned.* = SqlMockState.init(context.allocator);
    try state_container.putOwnedWithDeinit(SqlMockState, "plugin.sql.mock", owned, struct {
        fn deinit(allocator: std.mem.Allocator, value: *SqlMockState) void {
            value.deinit();
            allocator.destroy(value);
        }
    }.deinit);
    return (try state_container.get(SqlMockState, "plugin.sql.mock")).?;
}

fn parsePayload(comptime T: type, context: core.CommandHandlerContext) !std.json.Parsed(T) {
    const payload = context.payload_json orelse return error.MissingPayload;
    return std.json.parseFromSlice(T, context.allocator, payload, .{});
}

fn ensureConnectionRecord(state: *SqlMockState, connection: []const u8) !*ConnectionState {
    if (state.connections.getPtr(connection)) |entry| return entry;
    try state.connections.put(state.allocator, try state.allocator.dupe(u8, connection), .{});
    return state.connections.getPtr(connection).?;
}

fn open(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(ConnectionPayload, context);
    defer parsed.deinit();
    const state = try ensureState(context);
    const entry = try ensureConnectionRecord(state, parsed.value.connection);
    entry.open = true;
    const escaped = try common.jsonEscape(context.allocator, parsed.value.connection);
    defer context.allocator.free(escaped);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"opened\":true,\"connection\":\"{s}\"}}", .{escaped}), .owned_response_json = true };
}

fn close(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(ConnectionPayload, context);
    defer parsed.deinit();
    const state = try ensureState(context);
    const entry = state.connections.getPtr(parsed.value.connection) orelse return error.ConnectionNotFound;
    entry.open = false;
    return .{};
}

fn query(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(QueryPayload, context);
    defer parsed.deinit();
    const state = try ensureState(context);
    const entry = state.connections.getPtr(parsed.value.connection) orelse return error.ConnectionNotFound;
    if (!entry.open) return error.ConnectionClosed;
    if (entry.last_query) |value| context.allocator.free(value);
    entry.last_query = try context.allocator.dupe(u8, parsed.value.query);
    const conn = try common.jsonEscape(context.allocator, parsed.value.connection);
    defer context.allocator.free(conn);
    const query_escaped = try common.jsonEscape(context.allocator, parsed.value.query);
    defer context.allocator.free(query_escaped);
    return .{ .response_json = try std.fmt.allocPrint(context.allocator, "{{\"connection\":\"{s}\",\"query\":\"{s}\",\"rows\":[]}}", .{ conn, query_escaped }), .owned_response_json = true };
}

fn execute(_: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    var parsed = try parsePayload(ExecutePayload, context);
    defer parsed.deinit();
    const state = try ensureState(context);
    const entry = state.connections.getPtr(parsed.value.connection) orelse return error.ConnectionNotFound;
    if (!entry.open) return error.ConnectionClosed;
    if (entry.last_execute) |value| context.allocator.free(value);
    entry.last_execute = try context.allocator.dupe(u8, parsed.value.statement);
    return .{ .response_json = "{\"affectedRows\":1}", .owned_response_json = false };
}

test "sql plugin open query execute close flow works" {
    var state = core.StateContainer.init(std.testing.allocator);
    defer state.deinit();

    const open_payload = "{\"connection\":\"sqlite:app.db\"}";
    const query_payload = "{\"connection\":\"sqlite:app.db\",\"query\":\"select 1\"}";
    const execute_payload = "{\"connection\":\"sqlite:app.db\",\"statement\":\"update notes set title='x'\"}";

    const open_result = try open(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = open_payload });
    defer if (open_result.owned_response_json and open_result.response_json != null) std.testing.allocator.free(open_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, open_result.response_json.?, "opened") != null);

    const query_result = try query(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = query_payload });
    defer if (query_result.owned_response_json and query_result.response_json != null) std.testing.allocator.free(query_result.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, query_result.response_json.?, "rows") != null);

    const execute_result = try execute(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = execute_payload });
    try std.testing.expect(std.mem.indexOf(u8, execute_result.response_json.?, "affectedRows") != null);

    _ = try close(@ptrFromInt(1), .{ .allocator = std.testing.allocator, .state = &state, .payload_json = open_payload });
}
