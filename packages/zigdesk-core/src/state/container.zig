const std = @import("std");

pub const StateEntry = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        type_name: []const u8,
        deinit: *const fn (allocator: std.mem.Allocator, ptr: *anyopaque) void,
    };
};

pub const StateContainer = struct {
    allocator: std.mem.Allocator,
    entries: std.StringHashMapUnmanaged(StateEntry) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        var iterator = self.entries.iterator();
        while (iterator.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            entry.value_ptr.vtable.deinit(self.allocator, entry.value_ptr.ptr);
        }
        self.entries.deinit(self.allocator);
    }

    pub fn putValue(self: *Self, comptime T: type, key: []const u8, value: T) !void {
        const owned = try self.allocator.create(T);
        errdefer self.allocator.destroy(owned);
        owned.* = value;
        try self.putOwned(T, key, owned);
    }

    pub fn putOwned(self: *Self, comptime T: type, key: []const u8, value: *T) !void {
        try self.putOwnedWithDeinit(T, key, value, null);
    }

    pub fn putOwnedWithDeinit(
        self: *Self,
        comptime T: type,
        key: []const u8,
        value: *T,
        comptime custom_deinit: ?*const fn (allocator: std.mem.Allocator, value: *T) void,
    ) !void {
        if (self.entries.contains(key)) {
            return error.DuplicateStateKey;
        }

        const owned_key = try self.allocator.dupe(u8, key);
        errdefer self.allocator.free(owned_key);

        try self.entries.put(self.allocator, owned_key, .{
            .ptr = @ptrCast(value),
            .vtable = vtableFor(T, custom_deinit),
        });
    }

    pub fn get(self: *Self, comptime T: type, key: []const u8) !?*T {
        const entry = self.entries.get(key) orelse return null;
        if (!std.mem.eql(u8, entry.vtable.type_name, @typeName(T))) {
            return error.TypeMismatch;
        }
        return @ptrCast(@alignCast(entry.ptr));
    }

    pub fn getConst(self: *const Self, comptime T: type, key: []const u8) !?*const T {
        const entry = self.entries.get(key) orelse return null;
        if (!std.mem.eql(u8, entry.vtable.type_name, @typeName(T))) {
            return error.TypeMismatch;
        }
        return @ptrCast(@alignCast(entry.ptr));
    }

    pub fn remove(self: *Self, key: []const u8) bool {
        const removed = self.entries.fetchRemove(key) orelse return false;
        self.allocator.free(removed.key);
        removed.value.vtable.deinit(self.allocator, removed.value.ptr);
        return true;
    }
};

fn vtableFor(
    comptime T: type,
    comptime custom_deinit: ?*const fn (allocator: std.mem.Allocator, value: *T) void,
) *const StateEntry.VTable {
    return &struct {
        fn deinit(allocator: std.mem.Allocator, ptr: *anyopaque) void {
            const typed: *T = @ptrCast(@alignCast(ptr));
            if (custom_deinit) |deinit_fn| {
                deinit_fn(allocator, typed);
                return;
            }
            allocator.destroy(typed);
        }

        const value = StateEntry.VTable{
            .type_name = @typeName(T),
            .deinit = deinit,
        };
    }.value;
}

test "state container stores and retrieves typed value" {
    const Config = struct {
        enabled: bool,
        port: u16,
    };

    var container = StateContainer.init(std.testing.allocator);
    defer container.deinit();

    try container.putValue(Config, "plugin.fs.config", .{ .enabled = true, .port = 8080 });

    const value = (try container.get(Config, "plugin.fs.config")).?;
    try std.testing.expect(value.enabled);
    try std.testing.expectEqual(@as(u16, 8080), value.port);
}

test "state container rejects duplicate keys" {
    var container = StateContainer.init(std.testing.allocator);
    defer container.deinit();

    try container.putValue(u32, "core.executor", 1);
    try std.testing.expectError(error.DuplicateStateKey, container.putValue(u32, "core.executor", 2));
}

test "state container reports type mismatch" {
    var container = StateContainer.init(std.testing.allocator);
    defer container.deinit();

    try container.putValue(u32, "plugin.sql.pool", 42);
    try std.testing.expectError(error.TypeMismatch, container.get(bool, "plugin.sql.pool"));
}

test "state container supports owned entries with custom deinit" {
    const Counter = struct {
        value: usize = 0,
    };

    const Resource = struct {
        counter: *Counter,
    };

    const Hooks = struct {
        fn deinit(allocator: std.mem.Allocator, value: *Resource) void {
            value.counter.value += 1;
            allocator.destroy(value);
        }
    };

    var counter = Counter{};
    var container = StateContainer.init(std.testing.allocator);
    defer container.deinit();

    const resource = try std.testing.allocator.create(Resource);
    resource.* = .{ .counter = &counter };

    try container.putOwnedWithDeinit(Resource, "plugin.fs.resource", resource, Hooks.deinit);
    try std.testing.expect(container.remove("plugin.fs.resource"));
    try std.testing.expectEqual(@as(usize, 1), counter.value);
}
