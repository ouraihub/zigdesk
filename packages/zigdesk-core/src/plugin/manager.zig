const std = @import("std");
const authority = @import("zigdesk-authority");
const codegen = @import("zigdesk-codegen");
const command = @import("../command/root.zig");
const event = @import("../event/root.zig");
const state = @import("../state/root.zig");
const task = @import("../task/root.zig");
const window = @import("../window/root.zig");

pub const CommandDescriptor = authority.CommandDescriptor;
pub const CommandHandler = command.CommandHandler;
pub const CommandResult = command.CommandResult;
pub const CommandRegistry = command.CommandRegistry;
pub const Permission = codegen.Permission;
pub const EventBus = event.EventBus;
pub const StateContainer = state.StateContainer;
pub const TaskExecutor = task.TaskExecutor;
pub const WindowModel = window.WindowModel;

pub const PluginCommand = struct {
    descriptor: CommandDescriptor,
    handler: CommandHandler,
};

pub const PluginContext = struct {
    allocator: std.mem.Allocator,
    state: *StateContainer,
    event_bus: *EventBus,
    task_executor: *TaskExecutor,
};

pub const SetupHook = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, context: PluginContext) anyerror!void,
};

pub const WindowCreatedHook = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, context: PluginContext, window_model: WindowModel) anyerror!void,
};

pub const NavigationHook = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, context: PluginContext, window_label: []const u8, url: []const u8) anyerror!void,
};

pub const ShutdownHook = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, context: PluginContext) anyerror!void,
};

pub const PluginHooks = struct {
    setup: ?SetupHook = null,
    on_window_created: ?WindowCreatedHook = null,
    on_navigation: ?NavigationHook = null,
    on_shutdown: ?ShutdownHook = null,
};

pub const PluginDescriptor = struct {
    id: []const u8,
    version: []const u8,
    commands: []const PluginCommand = &.{},
    events: []const []const u8 = &.{},
    permissions: []const Permission = &.{},
    config_schema_ref: ?[]const u8 = null,
    js_package: ?[]const u8 = null,
};

pub const PluginRecord = struct {
    id: []const u8,
    version: []const u8,
    event_names: []const []const u8,
    permission_ids: []const []const u8,
    config_schema_ref: ?[]const u8 = null,
    js_package: ?[]const u8 = null,
    hooks: PluginHooks,
};

pub const PluginManager = struct {
    allocator: std.mem.Allocator,
    plugins: std.ArrayListUnmanaged(PluginRecord) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        for (self.plugins.items) |*plugin| {
            freePluginRecord(self.allocator, plugin);
        }
        self.plugins.deinit(self.allocator);
    }

    pub fn registerPlugin(self: *Self, descriptor: PluginDescriptor, hooks: PluginHooks, command_registry: *CommandRegistry) !void {
        if (self.getPlugin(descriptor.id) != null) {
            return error.DuplicatePluginId;
        }

        for (descriptor.commands) |plugin_command| {
            try command_registry.register(plugin_command.descriptor, plugin_command.handler);
        }

        try self.plugins.append(self.allocator, try clonePluginRecord(self.allocator, descriptor, hooks));
    }

    pub fn getPlugin(self: *Self, id: []const u8) ?*PluginRecord {
        for (self.plugins.items) |*plugin| {
            if (std.mem.eql(u8, plugin.id, id)) return plugin;
        }
        return null;
    }

    pub fn listPlugins(self: *const Self) []const PluginRecord {
        return self.plugins.items;
    }

    pub fn setupAll(self: *Self, context: PluginContext) !void {
        for (self.plugins.items) |plugin| {
            if (plugin.hooks.setup) |hook| {
                try hook.call(hook.ptr, context);
            }
        }
    }

    pub fn notifyWindowCreated(self: *Self, context: PluginContext, window_model: WindowModel) !void {
        for (self.plugins.items) |plugin| {
            if (plugin.hooks.on_window_created) |hook| {
                try hook.call(hook.ptr, context, window_model);
            }
        }
    }

    pub fn notifyNavigation(self: *Self, context: PluginContext, window_label: []const u8, url: []const u8) !void {
        for (self.plugins.items) |plugin| {
            if (plugin.hooks.on_navigation) |hook| {
                try hook.call(hook.ptr, context, window_label, url);
            }
        }
    }

    pub fn shutdownAll(self: *Self, context: PluginContext) !void {
        var index = self.plugins.items.len;
        while (index > 0) {
            index -= 1;
            const plugin = self.plugins.items[index];
            if (plugin.hooks.on_shutdown) |hook| {
                try hook.call(hook.ptr, context);
            }
        }
    }
};

fn clonePluginRecord(allocator: std.mem.Allocator, descriptor: PluginDescriptor, hooks: PluginHooks) !PluginRecord {
    const event_names = try allocator.alloc([]const u8, descriptor.events.len);
    errdefer allocator.free(event_names);
    for (descriptor.events, 0..) |event_name, index| {
        event_names[index] = try allocator.dupe(u8, event_name);
    }

    const permission_ids = try allocator.alloc([]const u8, descriptor.permissions.len);
    errdefer {
        for (permission_ids[0..descriptor.permissions.len]) |permission_id| allocator.free(permission_id);
        allocator.free(permission_ids);
    }
    for (descriptor.permissions, 0..) |permission, index| {
        permission_ids[index] = try allocator.dupe(u8, permission.identifier);
    }

    return .{
        .id = try allocator.dupe(u8, descriptor.id),
        .version = try allocator.dupe(u8, descriptor.version),
        .event_names = event_names,
        .permission_ids = permission_ids,
        .config_schema_ref = if (descriptor.config_schema_ref) |value| try allocator.dupe(u8, value) else null,
        .js_package = if (descriptor.js_package) |value| try allocator.dupe(u8, value) else null,
        .hooks = hooks,
    };
}

fn freePluginRecord(allocator: std.mem.Allocator, record: *PluginRecord) void {
    allocator.free(record.id);
    allocator.free(record.version);
    for (record.event_names) |event_name| allocator.free(event_name);
    allocator.free(record.event_names);
    for (record.permission_ids) |permission_id| allocator.free(permission_id);
    allocator.free(record.permission_ids);
    if (record.config_schema_ref) |value| allocator.free(value);
    if (record.js_package) |value| allocator.free(value);
}

test "plugin manager registers plugin and forwards commands to command registry" {
    const Noop = struct {
        fn call(_: *anyopaque, _: command.CommandHandlerContext) !CommandResult {
            return .{};
        }
    };

    var command_registry = CommandRegistry.init(std.testing.allocator);
    defer command_registry.deinit();

    var plugin_manager = PluginManager.init(std.testing.allocator);
    defer plugin_manager.deinit();

    try plugin_manager.registerPlugin(.{
        .id = "fs",
        .version = "0.1.0",
        .commands = &.{.{
            .descriptor = .{ .name = "fs.readTextFile", .plugin_id = "fs" },
            .handler = .{ .ptr = @ptrFromInt(1), .call = Noop.call },
        }},
        .events = &.{"fs.changed"},
        .permissions = &.{.{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
        }},
    }, .{}, &command_registry);

    try std.testing.expect(plugin_manager.getPlugin("fs") != null);
    try std.testing.expect(command_registry.getDescriptor("fs.readTextFile") != null);
    try std.testing.expectEqualStrings("fs.changed", plugin_manager.getPlugin("fs").?.event_names[0]);
}

test "plugin manager rejects duplicate plugin ids" {
    var command_registry = CommandRegistry.init(std.testing.allocator);
    defer command_registry.deinit();

    var plugin_manager = PluginManager.init(std.testing.allocator);
    defer plugin_manager.deinit();

    try plugin_manager.registerPlugin(.{ .id = "window", .version = "0.1.0" }, .{}, &command_registry);
    try std.testing.expectError(error.DuplicatePluginId, plugin_manager.registerPlugin(
        .{ .id = "window", .version = "0.2.0" },
        .{},
        &command_registry,
    ));
}

test "plugin manager runs setup and shutdown hooks" {
    const Capture = struct {
        setup_count: usize = 0,
        shutdown_count: usize = 0,

        fn setup(ptr: *anyopaque, _: PluginContext) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.setup_count += 1;
        }

        fn shutdown(ptr: *anyopaque, _: PluginContext) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.shutdown_count += 1;
        }
    };

    var command_registry = CommandRegistry.init(std.testing.allocator);
    defer command_registry.deinit();
    var plugin_manager = PluginManager.init(std.testing.allocator);
    defer plugin_manager.deinit();
    var state_container = StateContainer.init(std.testing.allocator);
    defer state_container.deinit();
    var event_bus = EventBus.init(std.testing.allocator);
    defer event_bus.deinit();
    var task_executor = TaskExecutor.init(std.testing.allocator);
    defer task_executor.deinit();

    var capture = Capture{};
    try plugin_manager.registerPlugin(.{ .id = "event", .version = "0.1.0" }, .{
        .setup = .{ .ptr = @ptrCast(&capture), .call = Capture.setup },
        .on_shutdown = .{ .ptr = @ptrCast(&capture), .call = Capture.shutdown },
    }, &command_registry);

    const context = PluginContext{
        .allocator = std.testing.allocator,
        .state = &state_container,
        .event_bus = &event_bus,
        .task_executor = &task_executor,
    };

    try plugin_manager.setupAll(context);
    try plugin_manager.shutdownAll(context);

    try std.testing.expectEqual(@as(usize, 1), capture.setup_count);
    try std.testing.expectEqual(@as(usize, 1), capture.shutdown_count);
}

test "plugin manager runs window created hook" {
    const Capture = struct {
        last_window_label: ?[]const u8 = null,

        fn onWindowCreated(ptr: *anyopaque, _: PluginContext, window_model: WindowModel) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.last_window_label = window_model.label;
        }
    };

    var command_registry = CommandRegistry.init(std.testing.allocator);
    defer command_registry.deinit();
    var plugin_manager = PluginManager.init(std.testing.allocator);
    defer plugin_manager.deinit();
    var state_container = StateContainer.init(std.testing.allocator);
    defer state_container.deinit();
    var event_bus = EventBus.init(std.testing.allocator);
    defer event_bus.deinit();
    var task_executor = TaskExecutor.init(std.testing.allocator);
    defer task_executor.deinit();

    var capture = Capture{};
    try plugin_manager.registerPlugin(.{ .id = "window", .version = "0.1.0" }, .{
        .on_window_created = .{ .ptr = @ptrCast(&capture), .call = Capture.onWindowCreated },
    }, &command_registry);

    try plugin_manager.notifyWindowCreated(.{
        .allocator = std.testing.allocator,
        .state = &state_container,
        .event_bus = &event_bus,
        .task_executor = &task_executor,
    }, .{ .label = "main", .title = "Main", .webview_label = "main" });

    try std.testing.expectEqualStrings("main", capture.last_window_label.?);
}
