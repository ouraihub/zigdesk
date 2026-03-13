const std = @import("std");

pub const MODULE_NAME = "core";

pub const ModuleStage = enum {
    app_builder,
};

pub const MODULE_STAGE: ModuleStage = .app_builder;

pub const command = @import("command/root.zig");
pub const window = @import("window/root.zig");
pub const state = @import("state/root.zig");
pub const event = @import("event/root.zig");
pub const channel = @import("channel/root.zig");
pub const task = @import("task/root.zig");
pub const plugin = @import("plugin/root.zig");
pub const app = @import("app/root.zig");

pub const CommandHandlerContext = command.CommandHandlerContext;
pub const CommandResult = command.CommandResult;
pub const CommandHandler = command.CommandHandler;
pub const CommandEntry = command.CommandEntry;
pub const CommandRegistry = command.CommandRegistry;
pub const ScopedArg = command.ScopedArg;
pub const WindowState = window.WindowState;
pub const WindowModel = window.WindowModel;
pub const WindowRegistry = window.WindowRegistry;
pub const StateEntry = state.StateEntry;
pub const StateContainer = state.StateContainer;
pub const InternalEvent = event.InternalEvent;
pub const InternalEventHandler = event.InternalEventHandler;
pub const FrontendEventDispatcher = event.FrontendEventDispatcher;
pub const EventBus = event.EventBus;
pub const ChannelState = channel.ChannelState;
pub const ChannelModel = channel.ChannelModel;
pub const FrontendChannelDispatcher = channel.FrontendChannelDispatcher;
pub const ChannelHub = channel.ChannelHub;
pub const TaskCompletion = task.TaskCompletion;
pub const TaskRunner = task.TaskRunner;
pub const TaskCompletionHandler = task.TaskCompletionHandler;
pub const TaskExecutor = task.TaskExecutor;
pub const PluginCommand = plugin.PluginCommand;
pub const PluginDescriptor = plugin.PluginDescriptor;
pub const PluginHooks = plugin.PluginHooks;
pub const PluginContext = plugin.PluginContext;
pub const PluginRecord = plugin.PluginRecord;
pub const PluginManager = plugin.PluginManager;
pub const App = app.App;
pub const AppBuilder = app.AppBuilder;
pub const PluginRegistration = app.PluginRegistration;
pub const CommandRegistration = app.CommandRegistration;

test {
    std.testing.refAllDecls(@This());
}

test "core exports command, window, and state stage" {
    try std.testing.expectEqualStrings("core", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .app_builder);
    try std.testing.expect(WindowState.ready == .ready);
    try std.testing.expect(ChannelState.open == .open);
    try std.testing.expect(plugin.PluginManager != void);
    try std.testing.expect(app.AppBuilder != void);
}
