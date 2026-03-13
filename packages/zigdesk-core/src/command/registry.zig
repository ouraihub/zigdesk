const std = @import("std");
const authority = @import("zigdesk-authority");
const event = @import("../event/root.zig");
const state = @import("../state/root.zig");
const window = @import("../window/root.zig");

pub const CommandDescriptor = authority.CommandDescriptor;
pub const ScopedArg = authority.ScopedArg;
pub const StateContainer = state.StateContainer;
pub const EventBus = event.EventBus;
pub const WindowRegistry = window.WindowRegistry;

pub const CommandResult = struct {
    response_json: ?[]const u8 = null,
    owned_response_json: bool = false,
};

pub const CommandHandlerContext = struct {
    allocator: std.mem.Allocator,
    payload_json: ?[]const u8 = null,
    window_label: ?[]const u8 = null,
    webview_label: ?[]const u8 = null,
    origin: ?[]const u8 = null,
    state: ?*StateContainer = null,
    event_bus: ?*EventBus = null,
    window_registry: ?*WindowRegistry = null,
};

pub const CommandHandler = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, context: CommandHandlerContext) anyerror!CommandResult,

    pub fn invoke(self: CommandHandler, context: CommandHandlerContext) !CommandResult {
        return self.call(self.ptr, context);
    }
};

pub const CommandEntry = struct {
    descriptor: CommandDescriptor,
    handler: CommandHandler,
};

pub const CommandRegistry = struct {
    allocator: std.mem.Allocator,
    entries: std.ArrayListUnmanaged(CommandEntry) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        for (self.entries.items) |*entry| {
            freeDescriptor(self.allocator, &entry.descriptor);
        }
        self.entries.deinit(self.allocator);
    }

    pub fn register(self: *Self, descriptor: CommandDescriptor, handler: CommandHandler) !void {
        if (self.getDescriptor(descriptor.name) != null) {
            return error.DuplicateCommandName;
        }

        try self.entries.append(self.allocator, .{
            .descriptor = try cloneDescriptor(self.allocator, descriptor),
            .handler = handler,
        });
    }

    pub fn getDescriptor(self: *const Self, name: []const u8) ?*const CommandDescriptor {
        for (self.entries.items) |*entry| {
            if (std.mem.eql(u8, entry.descriptor.name, name)) return &entry.descriptor;
        }
        return null;
    }

    pub fn getHandler(self: *const Self, name: []const u8) ?CommandHandler {
        for (self.entries.items) |entry| {
            if (std.mem.eql(u8, entry.descriptor.name, name)) return entry.handler;
        }
        return null;
    }

    pub fn list(self: *const Self) []const CommandEntry {
        return self.entries.items;
    }
};

fn cloneDescriptor(allocator: std.mem.Allocator, descriptor: CommandDescriptor) !CommandDescriptor {
    const cloned_scoped_args = try allocator.alloc(ScopedArg, descriptor.scoped_args.len);
    errdefer allocator.free(cloned_scoped_args);

    for (descriptor.scoped_args, 0..) |scoped_arg, index| {
        cloned_scoped_args[index] = .{
            .name = try allocator.dupe(u8, scoped_arg.name),
            .kind = scoped_arg.kind,
        };
    }

    return .{
        .name = try allocator.dupe(u8, descriptor.name),
        .plugin_id = if (descriptor.plugin_id) |plugin_id| try allocator.dupe(u8, plugin_id) else null,
        .scoped_args = cloned_scoped_args,
    };
}

fn freeDescriptor(allocator: std.mem.Allocator, descriptor: *CommandDescriptor) void {
    allocator.free(descriptor.name);
    if (descriptor.plugin_id) |plugin_id| allocator.free(plugin_id);
    for (descriptor.scoped_args) |scoped_arg| {
        allocator.free(scoped_arg.name);
    }
    allocator.free(descriptor.scoped_args);
}

test "command registry registers and resolves descriptor and handler" {
    const Capture = struct {
        count: usize = 0,

        fn call(ptr: *anyopaque, _: CommandHandlerContext) !CommandResult {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            return .{};
        }
    };

    var registry = CommandRegistry.init(std.testing.allocator);
    defer registry.deinit();

    var capture = Capture{};
    try registry.register(.{
        .name = "fs.readTextFile",
        .plugin_id = "fs",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    }, .{
        .ptr = @ptrCast(&capture),
        .call = Capture.call,
    });

    try std.testing.expect(registry.getDescriptor("fs.readTextFile") != null);
    try std.testing.expect(registry.getHandler("fs.readTextFile") != null);
    try std.testing.expectEqualStrings("fs", registry.getDescriptor("fs.readTextFile").?.plugin_id.?);

    const handler = registry.getHandler("fs.readTextFile").?;
    const result = try handler.invoke(.{ .allocator = std.testing.allocator });
    try std.testing.expect(result.response_json == null);
    try std.testing.expectEqual(@as(usize, 1), capture.count);
}

test "command registry rejects duplicate command names" {
    const Noop = struct {
        fn call(_: *anyopaque, _: CommandHandlerContext) !CommandResult {
            return .{};
        }
    };

    var registry = CommandRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.register(.{ .name = "window.show" }, .{ .ptr = @ptrFromInt(1), .call = Noop.call });
    try std.testing.expectError(error.DuplicateCommandName, registry.register(
        .{ .name = "window.show" },
        .{ .ptr = @ptrFromInt(1), .call = Noop.call },
    ));
}

test "command registry lists registered entries in insertion order" {
    const Noop = struct {
        fn call(_: *anyopaque, _: CommandHandlerContext) !CommandResult {
            return .{};
        }
    };

    var registry = CommandRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.register(.{ .name = "app.getMetadata" }, .{ .ptr = @ptrFromInt(1), .call = Noop.call });
    try registry.register(.{ .name = "window.show" }, .{ .ptr = @ptrFromInt(1), .call = Noop.call });

    const entries = registry.list();
    try std.testing.expectEqual(@as(usize, 2), entries.len);
    try std.testing.expectEqualStrings("app.getMetadata", entries[0].descriptor.name);
    try std.testing.expectEqualStrings("window.show", entries[1].descriptor.name);
}
