const std = @import("std");

pub const MODULE_NAME = "commands";

pub const CommandSpec = struct {
    name: []const u8,
    owner_module: []const u8,
};

pub const CommandSource = struct {
    module_name: []const u8,
    command_specs: []const CommandSpec,
};

pub const Catalog = struct {
    allocator: std.mem.Allocator,
    items: std.ArrayListUnmanaged(CommandSpec) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.items.deinit(self.allocator);
    }

    pub fn addSource(self: *Self, source: CommandSource) !void {
        for (source.command_specs) |spec| {
            if (self.contains(spec.name)) return error.DuplicateCommandName;
            try self.items.append(self.allocator, spec);
        }
    }

    pub fn contains(self: *const Self, name: []const u8) bool {
        for (self.items.items) |item| {
            if (std.mem.eql(u8, item.name, name)) return true;
        }
        return false;
    }

    pub fn len(self: *const Self) usize {
        return self.items.items.len;
    }

    pub fn list(self: *const Self) []const CommandSpec {
        return self.items.items;
    }
};

pub fn buildCatalog(allocator: std.mem.Allocator, sources: []const CommandSource) !Catalog {
    var catalog = Catalog.init(allocator);
    errdefer catalog.deinit();

    for (sources) |source| {
        try catalog.addSource(source);
    }

    return catalog;
}

test "command catalog preserves insertion order" {
    const source_a = CommandSource{ .module_name = "workspace", .command_specs = &.{
        .{ .name = "workspace.selectRoot", .owner_module = "workspace" },
        .{ .name = "workspace.getCurrent", .owner_module = "workspace" },
    } };
    const source_b = CommandSource{ .module_name = "settings", .command_specs = &.{
        .{ .name = "settings.get", .owner_module = "settings" },
    } };

    var catalog = try buildCatalog(std.testing.allocator, &.{ source_a, source_b });
    defer catalog.deinit();

    try std.testing.expectEqual(@as(usize, 3), catalog.len());
    try std.testing.expectEqualStrings("workspace.selectRoot", catalog.list()[0].name);
    try std.testing.expectEqualStrings("settings.get", catalog.list()[2].name);
}

test "command catalog rejects duplicate names" {
    const source_a = CommandSource{ .module_name = "workspace", .command_specs = &.{
        .{ .name = "workspace.getCurrent", .owner_module = "workspace" },
    } };
    const source_b = CommandSource{ .module_name = "notes", .command_specs = &.{
        .{ .name = "workspace.getCurrent", .owner_module = "notes" },
    } };

    try std.testing.expectError(error.DuplicateCommandName, buildCatalog(std.testing.allocator, &.{ source_a, source_b }));
}
