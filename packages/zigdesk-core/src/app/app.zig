const std = @import("std");
const foundation = @import("zigdesk-foundation");
const runtime = @import("zigdesk-runtime");
const authority = @import("zigdesk-authority");
const codegen = @import("zigdesk-codegen");
const command = @import("../command/root.zig");
const window = @import("../window/root.zig");
const state = @import("../state/root.zig");
const event = @import("../event/root.zig");
const channel = @import("../channel/root.zig");
const task = @import("../task/root.zig");
const plugin = @import("../plugin/root.zig");

pub const AppError = foundation.AppError;
pub const Logger = foundation.Logger;
pub const LogSink = foundation.LogSink;
pub const LogField = foundation.LogField;
pub const MemorySink = foundation.MemorySink;
pub const MultiSink = foundation.MultiSink;
pub const TraceContext = foundation.TraceContext;
pub const TraceContextProvider = foundation.TraceContextProvider;
pub const Runtime = runtime.Runtime;
pub const RuntimeEvent = runtime.RuntimeEvent;
pub const RuntimeEventHandler = runtime.RuntimeEventHandler;
pub const IpcMessage = runtime.IpcMessage;
pub const IpcHandler = runtime.IpcHandler;
pub const BootstrapInvokeRequest = runtime.BootstrapInvokeRequest;
pub const BootstrapEventRequest = runtime.BootstrapEventRequest;
pub const BootstrapCancelChannelRequest = runtime.BootstrapCancelChannelRequest;
pub const BootstrapResponseEnvelope = runtime.BootstrapResponseEnvelope;
pub const BootstrapErrorPayload = runtime.BootstrapErrorPayload;
pub const ResolvedManifest = codegen.ResolvedManifest;
pub const Capability = authority.Capability;
pub const Permission = authority.Permission;
pub const CommandDescriptor = authority.CommandDescriptor;
pub const CommandHandler = command.CommandHandler;
pub const CommandRegistry = command.CommandRegistry;
pub const WindowModel = window.WindowModel;
pub const WindowRegistry = window.WindowRegistry;
pub const StateContainer = state.StateContainer;
pub const EventBus = event.EventBus;
pub const FrontendEventDispatcher = event.FrontendEventDispatcher;
pub const ChannelHub = channel.ChannelHub;
pub const FrontendChannelDispatcher = channel.FrontendChannelDispatcher;
pub const TaskExecutor = task.TaskExecutor;
pub const PluginDescriptor = plugin.PluginDescriptor;
pub const PluginHooks = plugin.PluginHooks;
pub const PluginContext = plugin.PluginContext;
pub const PluginManager = plugin.PluginManager;
pub const CommandResult = command.CommandResult;

pub const CommandRegistration = struct {
    descriptor: CommandDescriptor,
    handler: CommandHandler,
};

pub const PluginRegistration = struct {
    descriptor: PluginDescriptor,
    hooks: PluginHooks = .{},
};

pub const FrontendSourceMode = enum {
    bundled,
    dev_server,
};

const RequestTraceState = struct {
    context: TraceContext = .{},

    fn current(ptr: *anyopaque) TraceContext {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        return self.context;
    }

    fn set(self: *@This(), next: TraceContext) void {
        self.context = next;
    }

    fn clear(self: *@This()) void {
        self.context = .{};
    }
};

pub const App = struct {
    allocator: std.mem.Allocator,
    manifest: ResolvedManifest,
    runtime: Runtime,
    capabilities: []const Capability,
    permissions: []const Permission,
    logger_sink: *MemorySink,
    logger_multi_sink: ?*MultiSink = null,
    logger: Logger,
    trace_state: *RequestTraceState,
    command_registry: CommandRegistry,
    window_registry: WindowRegistry,
    state_container: StateContainer,
    event_bus: EventBus,
    channel_hub: ChannelHub,
    task_executor: TaskExecutor,
    plugin_manager: PluginManager,
    bridges_activated: bool = false,

    const Self = @This();

    pub fn deinit(self: *Self) void {
        self.plugin_manager.deinit();
        self.task_executor.deinit();
        self.channel_hub.deinit();
        self.event_bus.deinit();
        self.state_container.deinit();
        self.window_registry.deinit();
        self.command_registry.deinit();
        self.logger.deinit();
        if (self.logger_multi_sink) |value| {
            value.deinit();
            self.allocator.destroy(value);
        }
        self.logger_sink.deinit();
        self.allocator.destroy(self.logger_sink);
        self.allocator.destroy(self.trace_state);
    }

    pub fn run(self: *Self) !void {
        try self.activateBridges();
        try self.runtime.run();
    }

    pub fn shutdown(self: *Self) !void {
        try self.plugin_manager.shutdownAll(self.pluginContext());
        try self.runtime.shutdown();
        self.task_executor.waitAll();
        _ = try self.task_executor.pumpCompletions();
    }

    pub fn activateBridges(self: *Self) !void {
        if (self.bridges_activated) return;

        self.event_bus.setFrontendDispatcher(.{ .ptr = @ptrCast(self), .call = frontendEventDispatch });
        self.channel_hub.setFrontendDispatcher(.{ .ptr = @ptrCast(self), .call = frontendChannelDispatch });
        self.runtime.setEventHandler(.{ .ptr = @ptrCast(self), .handle = runtimeEventHandler });
        self.runtime.setIpcHandler(.{ .ptr = @ptrCast(self), .handle = ipcHandler });

        self.bridges_activated = true;
    }

    pub fn getWindowRegistry(self: *Self) *WindowRegistry {
        return &self.window_registry;
    }

    pub fn getCommandRegistry(self: *Self) *CommandRegistry {
        return &self.command_registry;
    }

    fn pluginContext(self: *Self) PluginContext {
        return .{
            .allocator = self.allocator,
            .state = &self.state_container,
            .event_bus = &self.event_bus,
            .task_executor = &self.task_executor,
        };
    }

    fn runtimeEventHandler(ptr: *anyopaque, event_value: RuntimeEvent) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        switch (event_value.event_type) {
            .window_closed => {
                if (event_value.window_label) |label| {
                    _ = self.window_registry.handleRuntimeClosed(label);
                }
            },
            else => {},
        }
    }

    fn frontendEventDispatch(ptr: *anyopaque, target_window_label: ?[]const u8, payload_json: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));

        if (target_window_label) |label| {
            if (self.window_registry.getWindow(label)) |window_model| {
                if (window_model.runtime_window) |runtime_window| {
                    return runtime_window.emitToWebview(payload_json);
                }
            }
            return error.WindowNotFound;
        }

        for (self.window_registry.listWindows()) |window_model| {
            if (window_model.runtime_window) |runtime_window| {
                try runtime_window.emitToWebview(payload_json);
            }
        }
    }

    fn frontendChannelDispatch(ptr: *anyopaque, target_window_label: []const u8, payload_json: []const u8) !void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        if (self.window_registry.getWindow(target_window_label)) |window_model| {
            if (window_model.runtime_window) |runtime_window| {
                return runtime_window.emitToWebview(payload_json);
            }
        }
        return error.WindowNotFound;
    }

    fn ipcHandler(ptr: *anyopaque, message: IpcMessage) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.handleIpcMessage(message) catch {};
    }

    fn handleIpcMessage(self: *Self, message: IpcMessage) !void {
        if (std.mem.indexOf(u8, message.raw_json, "\"kind\":\"invoke\"") != null) {
            var parsed = try std.json.parseFromSlice(BootstrapInvokeRequest, self.allocator, message.raw_json, .{});
            defer parsed.deinit();
            return self.handleInvoke(message, parsed.value);
        }
        if (std.mem.indexOf(u8, message.raw_json, "\"kind\":\"event\"") != null) {
            var parsed = try std.json.parseFromSlice(BootstrapEventRequest, self.allocator, message.raw_json, .{});
            defer parsed.deinit();
            self.event_bus.emitInternal(parsed.value.name, parsed.value.payload_json);
            return;
        }
        if (std.mem.indexOf(u8, message.raw_json, "\"kind\":\"cancel_channel\"") != null) {
            var parsed = try std.json.parseFromSlice(BootstrapCancelChannelRequest, self.allocator, message.raw_json, .{});
            defer parsed.deinit();
            try self.channel_hub.cancelChannel(parsed.value.channel_id);
            return;
        }
    }

    fn handleInvoke(self: *Self, message: IpcMessage, request: BootstrapInvokeRequest) !void {
        const invoke_started_ms = std.time.milliTimestamp();
        const trace_id = request.trace_id orelse message.meta.trace_id orelse request.id;
        const request_context = TraceContext{
            .trace_id = trace_id,
            .request_id = request.id,
        };
        self.trace_state.set(request_context);
        defer self.trace_state.clear();

        var request_logger = self.logger.child("core").child("invoke").withFields(&.{
            LogField.string("command", request.command),
            LogField.string("window", message.meta.window_label),
            LogField.string("webview", message.meta.webview_label),
            LogField.string("origin", message.meta.origin),
        });
        request_logger.info("invoke received", &.{});

        const descriptor_ptr = self.command_registry.getDescriptor(request.command);
        if (descriptor_ptr == null) {
            const app_error = foundation.ErrorMapping.methodNotFound(request.command);
            request_logger.warn("invoke method not found", &.{
                LogField.string("errorCode", app_error.code),
                LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
            });
            return self.sendInvokeError(message.meta.window_label, request.id, trace_id, app_error);
        }

        const descriptor = descriptor_ptr.?;

        self.trace_state.set(.{
            .trace_id = trace_id,
            .request_id = request.id,
            .span_id = "authority",
        });

        const decision = try authority.DecisionEngine.evaluate(
            self.allocator,
            self.capabilities,
            self.permissions,
            .{
                .platform = self.manifest.platform orelse .windows,
                .window_label = message.meta.window_label,
                .webview_label = message.meta.webview_label,
                .origin = message.meta.origin,
                .command_name = request.command,
                .payload_json = request.payload_json,
                .command_descriptor = descriptor.*,
            },
        );
        defer {
            var owned = decision;
            owned.deinit();
        }

        var authority_logger = authority.AuthorityLogger.init(&self.logger);
        try authority_logger.recordDecision(self.allocator, .{
            .platform = self.manifest.platform orelse .windows,
            .window_label = message.meta.window_label,
            .webview_label = message.meta.webview_label,
            .origin = message.meta.origin,
            .command_name = request.command,
            .payload_json = request.payload_json,
            .command_descriptor = descriptor.*,
        }, decision);

        if (!decision.allow) {
            var app_error = decision.toAppError("authority denied command invocation");
            const authority_details = decision.toDetailsJsonAlloc(self.allocator) catch null;
            defer if (authority_details) |details_json| self.allocator.free(details_json);
            if (authority_details) |details_json| {
                app_error = app_error.withDetailsJson(details_json);
            }
            request_logger.warn("invoke denied by authority", &.{
                LogField.string("errorCode", app_error.code),
                LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
            });
            return self.sendInvokeError(message.meta.window_label, request.id, trace_id, app_error);
        }

        const handler = self.command_registry.getHandler(request.command) orelse {
            const app_error = foundation.ErrorMapping.methodNotFound(request.command);
            request_logger.warn("invoke handler missing", &.{
                LogField.string("errorCode", app_error.code),
                LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
            });
            return self.sendInvokeError(message.meta.window_label, request.id, trace_id, app_error);
        };

        self.trace_state.set(.{
            .trace_id = trace_id,
            .request_id = request.id,
            .span_id = "command",
        });
        request_logger.info("invoke dispatch started", &.{});

        const command_result = handler.invoke(.{
            .allocator = self.allocator,
            .payload_json = request.payload_json,
            .window_label = message.meta.window_label,
            .webview_label = message.meta.webview_label,
            .origin = message.meta.origin,
            .request_id = request.id,
            .trace_id = trace_id,
            .span_id = "command",
            .logger = &self.logger,
            .state = &self.state_container,
            .event_bus = &self.event_bus,
            .window_registry = &self.window_registry,
        }) catch |err| {
            const app_error = foundation.ErrorMapping.fromInternalError(err, .{});
            request_logger.@"error"("invoke dispatch failed", &.{
                LogField.string("errorCode", app_error.code),
                LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
            });
            return self.sendInvokeError(message.meta.window_label, request.id, trace_id, app_error);
        };
        defer if (command_result.owned_response_json and command_result.response_json != null) {
            self.allocator.free(command_result.response_json.?);
        };

        request_logger.info("invoke dispatch completed", &.{
            LogField.boolean("hasResponse", command_result.response_json != null),
            LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
        });

        if (self.window_registry.getWindow(message.meta.window_label)) |window_model| {
            if (window_model.runtime_window) |runtime_window| {
                self.trace_state.set(.{
                    .trace_id = trace_id,
                    .request_id = request.id,
                    .span_id = "response",
                });
                const response = BootstrapResponseEnvelope{
                    .id = request.id,
                    .trace_id = trace_id,
                    .ok = true,
                    .data_json = command_result.response_json,
                };
                const encoded = try response.toJsonAlloc(self.allocator);
                defer self.allocator.free(encoded);
                try runtime_window.emitToWebview(encoded);
                request_logger.info("invoke response emitted", &.{
                    LogField.boolean("ok", true),
                    LogField.uint("durationMs", elapsedSinceMs(invoke_started_ms)),
                });
            }
        }
    }

    fn elapsedSinceMs(started_ms: i64) u64 {
        const now_ms = std.time.milliTimestamp();
        const elapsed_ms = @max(@as(i64, 0), now_ms - started_ms);
        return @intCast(elapsed_ms);
    }

    fn sendInvokeError(self: *Self, window_label: []const u8, request_id: []const u8, trace_id: ?[]const u8, app_error: AppError) !void {
        if (self.window_registry.getWindow(window_label)) |window_model| {
            if (window_model.runtime_window) |runtime_window| {
                const response = BootstrapResponseEnvelope{
                    .id = request_id,
                    .trace_id = trace_id,
                    .ok = false,
                    .@"error" = .{
                        .code = app_error.code,
                        .message = app_error.message,
                        .retryable = app_error.retryable,
                        .details_json = app_error.details_json,
                    },
                };
                const encoded = try response.toJsonAlloc(self.allocator);
                defer self.allocator.free(encoded);
                try runtime_window.emitToWebview(encoded);
            }
        }
    }
};

pub const AppBuilder = struct {
    allocator: std.mem.Allocator,
    manifest: ?ResolvedManifest = null,
    runtime: ?Runtime = null,
    capabilities: []const Capability = &.{},
    permissions: []const Permission = &.{},
    frontend_source_mode: FrontendSourceMode = .bundled,
    dev_url_override: ?[]const u8 = null,
    external_log_sink: ?LogSink = null,
    commands: std.ArrayListUnmanaged(CommandRegistration) = .empty,
    plugins: std.ArrayListUnmanaged(PluginRegistration) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.commands.deinit(self.allocator);
        self.plugins.deinit(self.allocator);
    }

    pub fn withManifest(self: *Self, manifest: ResolvedManifest) *Self {
        self.manifest = manifest;
        return self;
    }

    pub fn withRuntime(self: *Self, runtime_value: Runtime) *Self {
        self.runtime = runtime_value;
        return self;
    }

    pub fn withCapabilities(self: *Self, capabilities: []const Capability) *Self {
        self.capabilities = capabilities;
        return self;
    }

    pub fn withPermissions(self: *Self, permissions: []const Permission) *Self {
        self.permissions = permissions;
        return self;
    }

    pub fn withFrontendSourceMode(self: *Self, mode: FrontendSourceMode) *Self {
        self.frontend_source_mode = mode;
        return self;
    }

    pub fn withDevUrlOverride(self: *Self, dev_url: []const u8) *Self {
        self.dev_url_override = dev_url;
        self.frontend_source_mode = .dev_server;
        return self;
    }

    pub fn withLogSink(self: *Self, sink: LogSink) *Self {
        self.external_log_sink = sink;
        return self;
    }

    pub fn withCommand(self: *Self, registration: CommandRegistration) !*Self {
        try self.commands.append(self.allocator, registration);
        return self;
    }

    pub fn withPlugin(self: *Self, registration: PluginRegistration) !*Self {
        try self.plugins.append(self.allocator, registration);
        return self;
    }

    pub fn build(self: *Self) !App {
        const manifest = self.manifest orelse return error.MissingManifest;
        const runtime_value = self.runtime orelse return error.MissingRuntime;
        const frontend_source = try self.resolveFrontendSource(manifest);

        const logger_sink = try self.allocator.create(MemorySink);
        logger_sink.* = MemorySink.init(self.allocator, 64);
        errdefer {
            logger_sink.deinit();
            self.allocator.destroy(logger_sink);
        }

        const trace_state = try self.allocator.create(RequestTraceState);
        errdefer self.allocator.destroy(trace_state);
        trace_state.* = .{};

        var app = App{
            .allocator = self.allocator,
            .manifest = manifest,
            .runtime = runtime_value,
            .capabilities = self.capabilities,
            .permissions = self.permissions,
            .logger_sink = logger_sink,
            .trace_state = trace_state,
            .logger = undefined,
            .command_registry = CommandRegistry.init(self.allocator),
            .window_registry = WindowRegistry.init(self.allocator),
            .state_container = StateContainer.init(self.allocator),
            .event_bus = EventBus.init(self.allocator),
            .channel_hub = ChannelHub.init(self.allocator),
            .task_executor = TaskExecutor.init(self.allocator),
            .plugin_manager = PluginManager.init(self.allocator),
        };
        errdefer app.deinit();

        if (self.external_log_sink) |external_log_sink| {
            app.logger_multi_sink = try self.allocator.create(MultiSink);
            errdefer self.allocator.destroy(app.logger_multi_sink.?);
            app.logger_multi_sink.?.* = try MultiSink.init(self.allocator, &.{
                app.logger_sink.asLogSink(),
                external_log_sink,
            });
            app.logger = Logger.initWithOptions(app.logger_multi_sink.?.asLogSink(), .{
                .min_level = .info,
                .trace_context_provider = .{
                    .ptr = @ptrCast(app.trace_state),
                    .current = RequestTraceState.current,
                },
            });
        } else {
            app.logger = Logger.initWithOptions(app.logger_sink.asLogSink(), .{
                .min_level = .info,
                .trace_context_provider = .{
                    .ptr = @ptrCast(app.trace_state),
                    .current = RequestTraceState.current,
                },
            });
        }

        app.event_bus.setTraceContextProvider(.{
            .ptr = @ptrCast(app.trace_state),
            .current = RequestTraceState.current,
        });
        app.channel_hub.setTraceContextProvider(.{
            .ptr = @ptrCast(app.trace_state),
            .current = RequestTraceState.current,
        });

        try app.state_container.putValue(ResolvedManifest, "core.manifest", manifest);

        for (self.commands.items) |command_registration| {
            try app.command_registry.register(command_registration.descriptor, command_registration.handler);
        }

        for (self.plugins.items) |plugin_registration| {
            try app.plugin_manager.registerPlugin(plugin_registration.descriptor, plugin_registration.hooks, &app.command_registry);
        }

        for (manifest.value.app.windows, 0..) |window_config, index| {
            const runtime_window = try app.runtime.createWindow(.{
                .label = window_config.label,
                .title = window_config.title,
                .width = window_config.width,
                .height = window_config.height,
                .resizable = window_config.resizable,
                .visible = window_config.visible,
                .content_source = frontend_source,
            });
            const window_model = WindowModel{
                .label = window_config.label,
                .title = window_config.title,
                .is_main = index == 0,
                .webview_label = window_config.label,
                .capability_ids = manifest.value.app.security.capabilities,
                .state = .ready,
                .runtime_window = runtime_window,
            };
            try app.window_registry.registerWindow(window_model);
            try app.plugin_manager.notifyWindowCreated(app.pluginContext(), window_model);
        }

        try app.plugin_manager.setupAll(app.pluginContext());
        return app;
    }

    fn resolveFrontendSource(self: *const Self, manifest: ResolvedManifest) !runtime.ContentSource {
        return switch (self.frontend_source_mode) {
            .bundled => .{ .bundled_dir = manifest.value.build.frontendDist },
            .dev_server => .{ .dev_server = self.dev_url_override orelse (manifest.value.build.devUrl orelse return error.MissingDevUrl) },
        };
    }
};

test "app builder builds app and registers windows commands and plugins" {
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    const Capture = struct {
        setup_count: usize = 0,

        fn noop(_: *anyopaque, _: command.CommandHandlerContext) !CommandResult {
            return .{};
        }

        fn setup(ptr: *anyopaque, _: PluginContext) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.setup_count += 1;
        }
    };

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var capture = Capture{};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "MyApp",
            .identifier = "com.example.myapp",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .permissions = &.{"app.default"},
    }}).withPermissions(&.{.{
        .identifier = "app.default",
        .commands = .{ .allow = &.{"app.getMetadata"} },
    }});
    _ = try builder.withCommand(.{
        .descriptor = .{ .name = "app.getMetadata", .plugin_id = "app" },
        .handler = .{ .ptr = @ptrCast(&capture), .call = Capture.noop },
    });
    _ = try builder.withPlugin(.{
        .descriptor = .{ .id = "app", .version = "0.1.0" },
        .hooks = .{ .setup = .{ .ptr = @ptrCast(&capture), .call = Capture.setup } },
    });

    var app = try builder.build();
    defer app.deinit();

    try std.testing.expectEqual(@as(usize, 1), app.window_registry.listWindows().len);
    try std.testing.expect(app.command_registry.getDescriptor("app.getMetadata") != null);
    try std.testing.expectEqual(@as(usize, 1), capture.setup_count);
}

test "app builder can create dev server windows from manifest devUrl" {
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "MyApp",
            .identifier = "com.example.myapp",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist", .devUrl = "http://127.0.0.1:43110/?smoke=1" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{} },
            },
        },
    }).withRuntime(mock_runtime.asRuntime()).withFrontendSourceMode(.dev_server);

    var app = try builder.build();
    defer app.deinit();

    const mock_window = mock_runtime.getMockWindow("main").?;
    try std.testing.expect(mock_window.current_content_source != null);
    try std.testing.expect(mock_window.current_content_source.?.kind() == .dev_server);
    try std.testing.expectEqualStrings("http://127.0.0.1:43110/?smoke=1", mock_window.current_content_source.?.value());
}

test "app handles invoke through runtime bridge and returns response" {
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    const Capture = struct {
        allocator: std.mem.Allocator,
        count: usize = 0,
        trace_id: ?[]const u8 = null,
        request_id: ?[]const u8 = null,
        span_id: ?[]const u8 = null,

        fn deinit(self: *@This()) void {
            if (self.trace_id) |value| self.allocator.free(value);
            if (self.request_id) |value| self.allocator.free(value);
            if (self.span_id) |value| self.allocator.free(value);
        }

        fn call(ptr: *anyopaque, context: command.CommandHandlerContext) !CommandResult {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            if (self.trace_id) |value| self.allocator.free(value);
            if (self.request_id) |value| self.allocator.free(value);
            if (self.span_id) |value| self.allocator.free(value);
            self.trace_id = if (context.trace_id) |value| try self.allocator.dupe(u8, value) else null;
            self.request_id = if (context.request_id) |value| try self.allocator.dupe(u8, value) else null;
            self.span_id = if (context.span_id) |value| try self.allocator.dupe(u8, value) else null;
            return .{ .response_json = "{\"app\":\"ok\"}" };
        }
    };

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "MyApp",
            .identifier = "com.example.myapp",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"app.default"},
    }}).withPermissions(&.{.{
        .identifier = "app.default",
        .commands = .{ .allow = &.{"app.getMetadata"} },
    }});
    _ = try builder.withCommand(.{
        .descriptor = .{ .name = "app.getMetadata", .plugin_id = "app" },
        .handler = .{ .ptr = @ptrCast(&capture), .call = Capture.call },
    });

    var app = try builder.build();
    defer app.deinit();
    try app.run();

    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_01",
        .trace_id = "trc_cmd_01",
    }, .{
        .id = "req_01",
        .trace_id = "trc_cmd_01",
        .command = "app.getMetadata",
        .payload_json = "{}",
    });

    const mock_window = mock_runtime.getMockWindow("main").?;
    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expectEqualStrings("trc_cmd_01", capture.trace_id.?);
    try std.testing.expectEqualStrings("req_01", capture.request_id.?);
    try std.testing.expectEqualStrings("command", capture.span_id.?);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"kind\":\"response\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"trace_id\":\"trc_cmd_01\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"data_json\":\"{\\\"app\\\":\\\"ok\\\"}\"") != null);
    try std.testing.expect(app.logger_sink.count() > 0);
    try std.testing.expectEqualStrings("trc_cmd_01", app.logger_sink.latest().?.trace_id.?);
    try std.testing.expectEqualStrings("req_01", app.logger_sink.latest().?.request_id.?);
    try std.testing.expect(app.logger_sink.latest().?.duration_ms != null);
}

test "app returns trace id on invoke error responses" {
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    const Capture = struct {
        fn call(_: *anyopaque, _: command.CommandHandlerContext) !CommandResult {
            return error.UnexpectedFailure;
        }
    };

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "MyApp",
            .identifier = "com.example.myapp",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"app.default"},
    }}).withPermissions(&.{.{
        .identifier = "app.default",
        .commands = .{ .allow = &.{"app.getMetadata"} },
    }});
    _ = try builder.withCommand(.{
        .descriptor = .{ .name = "app.getMetadata", .plugin_id = "app" },
        .handler = .{ .ptr = @ptrFromInt(1), .call = Capture.call },
    });

    var app = try builder.build();
    defer app.deinit();
    try app.run();

    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_err_01",
        .trace_id = "trc_err_01",
    }, .{
        .id = "req_err_01",
        .trace_id = "trc_err_01",
        .command = "app.getMetadata",
        .payload_json = "{}",
    });

    const mock_window = mock_runtime.getMockWindow("main").?;
    const latest = mock_window.latestEmittedMessage().?;
    try std.testing.expect(std.mem.indexOf(u8, latest, "\"ok\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, latest, "\"trace_id\":\"trc_err_01\"") != null);
    try std.testing.expect(app.logger_sink.count() > 0);
    try std.testing.expectEqualStrings("trc_err_01", app.logger_sink.latest().?.trace_id.?);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.CORE_INTERNAL_ERROR, app.logger_sink.latest().?.error_code.?);
    try std.testing.expect(app.logger_sink.latest().?.duration_ms != null);
}
