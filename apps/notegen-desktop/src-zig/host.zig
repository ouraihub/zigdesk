const std = @import("std");
const foundation = @import("zigdesk-foundation");
const codegen = @import("zigdesk-codegen");
const core = @import("zigdesk-core");
const runtime_native = @import("zigdesk-runtime-native");
const runtime_mock = @import("zigdesk-runtime-native").MockRuntime;
const plugins = @import("zigdesk-plugins");

const commands = @import("commands/root.zig");
const workspace = @import("workspace/root.zig");
const notes = @import("notes/root.zig");
const settings = @import("settings/root.zig");
const search = @import("search/root.zig");

pub const project_root = "apps/notegen-desktop";
pub const manifest_file = project_root ++ "/zigdesk.json";
pub const capabilities_dir = project_root ++ "/capabilities";
pub const permissions_dir = project_root ++ "/permissions";
pub const startup_log_file = project_root ++ "/target/logs/startup.jsonl";

const TestErrorPayload = struct {
    code: []const u8,
    message: []const u8,
    retryable: ?bool = null,
    details_json: ?[]const u8 = null,
};

const TestResponseEnvelope = struct {
    id: []const u8,
    trace_id: ?[]const u8 = null,
    kind: []const u8,
    ok: bool,
    data_json: ?[]const u8 = null,
    @"error": ?TestErrorPayload = null,
};

const TestEventEnvelope = struct {
    kind: []const u8,
    name: []const u8,
    trace_id: ?[]const u8 = null,
    scope: []const u8,
    target_window_label: ?[]const u8 = null,
    payload_json: ?[]const u8 = null,
};

const StoreBaseDirSetup = struct {
    base_dir: []const u8,

    fn setup(ptr: *anyopaque, context: core.PluginContext) !void {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        try context.state.putValue([]const u8, "plugin.store.base_dir", self.base_dir);
    }
};

pub const Host = struct {
    allocator: std.mem.Allocator,
    workspace_module: workspace.Module,
    notes_module: notes.Module,
    settings_module: settings.Module,
    search_module: search.Module,
    store_base_dir: []const u8,
    store_base_dir_setup: StoreBaseDirSetup,
    command_catalog: commands.Catalog,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) !Self {
        return initWithStoreBaseDir(allocator, settings.DEFAULT_STORE_BASE_DIR);
    }

    pub fn initWithStoreBaseDir(allocator: std.mem.Allocator, store_base_dir: []const u8) !Self {
        var host: Self = undefined;
        host.allocator = allocator;
        host.workspace_module = workspace.Module.initWithAllocator(allocator);
        host.notes_module = notes.Module.init(allocator);
        host.settings_module = settings.Module.initWithAllocator(allocator);
        host.search_module = search.Module.init();
        host.store_base_dir = store_base_dir;
        host.store_base_dir_setup = .{ .base_dir = store_base_dir };

        var catalog = try commands.buildCatalog(allocator, &.{
            host.workspace_module.commandSource(),
            host.notes_module.commandSource(),
            host.settings_module.commandSource(),
            host.search_module.commandSource(),
        });
        errdefer catalog.deinit();
        host.command_catalog = catalog;
        return host;
    }

    pub fn deinit(self: *Self) void {
        self.workspace_module.deinit();
        self.settings_module.deinit();
        self.command_catalog.deinit();
    }

    pub fn configureBuilder(self: *Self, builder: *core.AppBuilder) !void {
        self.notes_module.workspace_module = &self.workspace_module;
        self.search_module.workspace_module = &self.workspace_module;
        try self.workspace_module.registerCommands(builder);
        try self.notes_module.registerCommands(builder);
        try self.settings_module.registerCommands(builder);
        try self.search_module.registerCommands(builder);

        var store_plugin = plugins.createStorePlugin();
        store_plugin.hooks = .{ .setup = .{ .ptr = @ptrCast(&self.store_base_dir_setup), .call = StoreBaseDirSetup.setup } };
        _ = try builder.withPlugin(store_plugin);
    }
};

pub fn run(allocator: std.mem.Allocator) !void {
    var console_sink = foundation.ConsoleSink.init(.info, .compatibility);
    const startup_log_path = try allocator.dupe(u8, startup_log_file);
    defer allocator.free(startup_log_path);

    if (foundation.JsonlFileSink.init(allocator, startup_log_path, 2 * 1024 * 1024)) |file_sink_value| {
        var file_sink = file_sink_value;
        defer file_sink.deinit();

        var multi_sink = try foundation.MultiSink.init(allocator, &.{
            console_sink.asLogSink(),
            file_sink.asLogSink(),
        });
        defer multi_sink.deinit();

        var startup_logger_root = foundation.Logger.init(multi_sink.asLogSink(), .info);
        defer startup_logger_root.deinit();

        var startup_logger = startup_logger_root.child("notegen").child("startup");
        startup_logger.info("startup logger ready", &.{
            foundation.LogField.string("logPath", startup_log_path),
            foundation.LogField.boolean("fileLogging", true),
        });

        return runWithStartupLogger(allocator, startup_logger, multi_sink.asLogSink());
    } else |_| {
        var startup_logger_root = foundation.Logger.init(console_sink.asLogSink(), .info);
        defer startup_logger_root.deinit();

        var startup_logger = startup_logger_root.child("notegen").child("startup");
        startup_logger.warn("startup logger fallback to console only", &.{
            foundation.LogField.string("logPath", startup_log_path),
            foundation.LogField.boolean("fileLogging", false),
        });

        return runWithStartupLogger(allocator, startup_logger, console_sink.asLogSink());
    }
}

fn runWithStartupLogger(allocator: std.mem.Allocator, startup_logger: foundation.SubsystemLogger, log_sink: foundation.LogSink) !void {
    startup_logger.info("loading manifest", &.{
        foundation.LogField.string("manifestFile", manifest_file),
    });

    const manifest_source = try std.fs.cwd().readFileAlloc(allocator, manifest_file, 256 * 1024);
    defer allocator.free(manifest_source);

    var parsed_manifest = try codegen.parseManifest(allocator, manifest_source);
    defer parsed_manifest.deinit();

    var resolved_manifest = codegen.resolveManifestForPlatform(parsed_manifest.value, .{}, .windows);

    var loaded_capabilities = try codegen.loadCapabilitiesFromDir(allocator, capabilities_dir);
    defer loaded_capabilities.deinit();

    var loaded_permissions = try codegen.loadPermissionsFromDir(allocator, permissions_dir);
    defer loaded_permissions.deinit();

    startup_logger.info("loaded manifest and security configuration", &.{
        foundation.LogField.uint("capabilities", @as(u64, loaded_capabilities.slice().len)),
        foundation.LogField.uint("permissions", @as(u64, loaded_permissions.slice().len)),
    });

    const frontend_dist = try std.fs.path.join(allocator, &.{ project_root, "dist" });
    defer allocator.free(frontend_dist);
    resolved_manifest.value.build.frontendDist = frontend_dist;

    startup_logger.info("resolved frontend dist", &.{
        foundation.LogField.string("frontendDist", frontend_dist),
    });

    var runtime = runtime_native.WindowsRuntime.init(allocator, .{});
    defer runtime.deinit();

    if (runtime.create_environment_proc == null) {
        startup_logger.@"error"("WebView2 environment entry unavailable", &.{
            foundation.LogField.string("backend", runtime.backendName()),
        });
        return error.WebView2Unavailable;
    }

    startup_logger.info("runtime initialized", &.{
        foundation.LogField.string("backend", runtime.backendName()),
    });

    var product_host = try Host.init(allocator);
    defer product_host.deinit();

    var builder = core.AppBuilder.init(allocator);
    defer builder.deinit();

    _ = builder.withManifest(resolved_manifest)
        .withRuntime(runtime.asRuntime())
        .withLogSink(log_sink)
        .withCapabilities(loaded_capabilities.slice())
        .withPermissions(loaded_permissions.slice());

    try product_host.configureBuilder(&builder);

    _ = try builder.withPlugin(plugins.createAppPlugin());

    startup_logger.info("builder configured", &.{
        foundation.LogField.uint("commands", @as(u64, product_host.command_catalog.len())),
    });

    var app = try builder.build();
    defer app.deinit();

    startup_logger.info("launching bundled window", &.{
        foundation.LogField.string("backend", runtime.backendName()),
        foundation.LogField.string("frontendDist", frontend_dist),
    });
    try app.run();
    startup_logger.info("app run completed", &.{});
}

test "host assembles currently implemented product command names" {
    var host = try Host.init(std.testing.allocator);
    defer host.deinit();

    try std.testing.expectEqual(@as(usize, 13), host.command_catalog.len());
    try std.testing.expect(host.command_catalog.contains("workspace.selectRoot"));
    try std.testing.expect(host.command_catalog.contains("notes.list"));
    try std.testing.expect(host.command_catalog.contains("notes.read"));
    try std.testing.expect(host.command_catalog.contains("notes.create"));
    try std.testing.expect(host.command_catalog.contains("notes.save"));
    try std.testing.expect(host.command_catalog.contains("notes.rename"));
    try std.testing.expect(host.command_catalog.contains("notes.delete"));
    try std.testing.expect(host.command_catalog.contains("settings.set"));
    try std.testing.expect(host.command_catalog.contains("search.rebuild"));
}

fn invokeAndReadLatest(mock_runtime: *runtime_mock, request_id: []const u8, command: []const u8, payload_json: ?[]const u8) ![]const u8 {
    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = request_id,
    }, .{
        .id = request_id,
        .command = command,
        .payload_json = payload_json,
    });

    return mock_runtime.getMockWindow("main").?.latestEmittedMessage().?;
}

fn parseResponseEnvelope(allocator: std.mem.Allocator, message: []const u8) !std.json.Parsed(TestResponseEnvelope) {
    return std.json.parseFromSlice(TestResponseEnvelope, allocator, message, .{});
}

fn parseEventEnvelope(allocator: std.mem.Allocator, message: []const u8) !std.json.Parsed(TestEventEnvelope) {
    return std.json.parseFromSlice(TestEventEnvelope, allocator, message, .{});
}

test "host emits compatibility console logs for invoke flow" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        stdout: std.ArrayListUnmanaged(u8) = .empty,

        fn deinit(self: *@This()) void {
            self.stdout.deinit(self.allocator);
        }

        fn emit(ptr: *anyopaque, _: bool, bytes: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            try self.stdout.appendSlice(self.allocator, bytes);
        }
    };

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    var console_sink = foundation.ConsoleSink.init(.info, .compatibility);
    console_sink.stderr_for_warn_and_error = false;
    console_sink.setEmitter(&capture, Capture.emit);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"workspace.default"},
    }}).withPermissions(&.{.{
        .identifier = "workspace.default",
        .commands = .{ .allow = &.{workspace.CommandNames.list_recent} },
    }}).withLogSink(console_sink.asLogSink());

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    try mock_runtime_value.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_host_log_01",
        .trace_id = "trc_host_log_01",
    }, .{
        .id = "req_host_log_01",
        .trace_id = "trc_host_log_01",
        .command = workspace.CommandNames.list_recent,
        .payload_json = null,
    });

    try std.testing.expect(std.mem.indexOf(u8, capture.stdout.items, "TraceId:trc_host_log_01|ME:core/invoke|RT:") != null);
    try std.testing.expect(std.mem.indexOf(u8, capture.stdout.items, "|BT:N|ET:N\n") != null);
}

test "host configureBuilder registers workspace commands through invoke flow" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    const escaped = try workspace.jsonEscape(std.testing.allocator, root);
    defer std.testing.allocator.free(escaped);
    const payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"rootPath\":\"{s}\"}}", .{escaped});
    defer std.testing.allocator.free(payload);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"workspace.default"},
    }}).withPermissions(&.{.{
        .identifier = "workspace.default",
        .commands = .{ .allow = &.{ workspace.CommandNames.select_root, workspace.CommandNames.get_current, workspace.CommandNames.list_recent } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const select_message = try invokeAndReadLatest(&mock_runtime_value, "req_workspace_01", workspace.CommandNames.select_root, payload);
    const main_window = mock_runtime_value.getMockWindow("main").?;
    try std.testing.expectEqual(@as(usize, 2), main_window.emitted_messages.items.len);
    var workspace_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[0]);
    defer workspace_event.deinit();
    try std.testing.expectEqualStrings("event", workspace_event.value.kind);
    try std.testing.expectEqualStrings("workspace.changed", workspace_event.value.name);
    try std.testing.expect(workspace_event.value.payload_json != null);
    try std.testing.expect(std.mem.indexOf(u8, workspace_event.value.payload_json.?, escaped) != null);

    var select_envelope = try parseResponseEnvelope(std.testing.allocator, select_message);
    defer select_envelope.deinit();
    try std.testing.expect(select_envelope.value.ok);
    try std.testing.expect(select_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, select_envelope.value.data_json.?, escaped) != null);

    const current_message = try invokeAndReadLatest(&mock_runtime_value, "req_workspace_02", workspace.CommandNames.get_current, null);
    var current_envelope = try parseResponseEnvelope(std.testing.allocator, current_message);
    defer current_envelope.deinit();
    try std.testing.expect(current_envelope.value.ok);
    try std.testing.expect(current_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, current_envelope.value.data_json.?, escaped) != null);

    const recent_message = try invokeAndReadLatest(&mock_runtime_value, "req_workspace_03", workspace.CommandNames.list_recent, null);
    var recent_envelope = try parseResponseEnvelope(std.testing.allocator, recent_message);
    defer recent_envelope.deinit();
    try std.testing.expect(recent_envelope.value.ok);
    try std.testing.expectEqualStrings("{\"recentWorkspaces\":[]}", recent_envelope.value.data_json.?);
}

test "host workspace invoke returns structured error for invalid payload" {
    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"workspace.default"},
    }}).withPermissions(&.{.{
        .identifier = "workspace.default",
        .commands = .{ .allow = &.{ workspace.CommandNames.select_root, workspace.CommandNames.get_current } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_workspace_err_01", workspace.CommandNames.select_root, "{\"rootPath\":\"\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_VALUE_OUT_OF_RANGE"));
}

test "host authority denial includes structured diagnostics details" {
    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"workspace.default"},
    }}).withPermissions(&.{.{
        .identifier = "workspace.default",
        .commands = .{ .allow = &.{ workspace.CommandNames.select_root, workspace.CommandNames.get_current } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_authority_err_01", settings.CommandNames.get, null);
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "AUTHORITY_DENIED"));
    try std.testing.expect(envelope.value.@"error".?.details_json != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.@"error".?.details_json.?, "matchedCapabilities") != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.@"error".?.details_json.?, "main-desktop") != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.@"error".?.details_json.?, "AUTHORITY_DENIED") != null);
}

test "host settings invoke persists across app restart" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    var product_host = try Host.initWithStoreBaseDir(std.testing.allocator, root);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"settings.default"},
    }}).withPermissions(&.{.{
        .identifier = "settings.default",
        .commands = .{ .allow = &.{ settings.CommandNames.get, settings.CommandNames.set } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const set_message = try invokeAndReadLatest(&mock_runtime_value, "req_settings_01", settings.CommandNames.set, "{\"theme\":\"dark\",\"recentWorkspaces\":[\"notes\"]}");
    const main_window = mock_runtime_value.getMockWindow("main").?;
    try std.testing.expectEqual(@as(usize, 2), main_window.emitted_messages.items.len);
    var settings_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[0]);
    defer settings_event.deinit();
    try std.testing.expectEqualStrings("settings.changed", settings_event.value.name);
    try std.testing.expect(settings_event.value.payload_json != null);
    try std.testing.expect(std.mem.indexOf(u8, settings_event.value.payload_json.?, "dark") != null);

    var set_envelope = try parseResponseEnvelope(std.testing.allocator, set_message);
    defer set_envelope.deinit();
    try std.testing.expect(set_envelope.value.ok);

    const get_message = try invokeAndReadLatest(&mock_runtime_value, "req_settings_02", settings.CommandNames.get, null);
    var get_envelope = try parseResponseEnvelope(std.testing.allocator, get_message);
    defer get_envelope.deinit();
    try std.testing.expect(get_envelope.value.ok);
    try std.testing.expect(std.mem.indexOf(u8, get_envelope.value.data_json.?, "dark") != null);

    var second_runtime = runtime_mock.init(std.testing.allocator, .{});
    defer second_runtime.deinit();
    var second_builder = core.AppBuilder.init(std.testing.allocator);
    defer second_builder.deinit();
    var second_host = try Host.initWithStoreBaseDir(std.testing.allocator, root);
    defer second_host.deinit();

    _ = second_builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(second_runtime.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"settings.default"},
    }}).withPermissions(&.{.{
        .identifier = "settings.default",
        .commands = .{ .allow = &.{ settings.CommandNames.get, settings.CommandNames.set } },
    }});

    try second_host.configureBuilder(&second_builder);
    _ = try second_builder.withPlugin(plugins.createAppPlugin());

    var second_app = try second_builder.build();
    defer second_app.deinit();
    try second_app.run();

    const persisted_message = try invokeAndReadLatest(&second_runtime, "req_settings_03", settings.CommandNames.get, null);
    var persisted_envelope = try parseResponseEnvelope(std.testing.allocator, persisted_message);
    defer persisted_envelope.deinit();
    try std.testing.expect(persisted_envelope.value.ok);
    try std.testing.expect(std.mem.indexOf(u8, persisted_envelope.value.data_json.?, "dark") != null);
    try std.testing.expect(std.mem.indexOf(u8, persisted_envelope.value.data_json.?, "notes") != null);
}

test "host settings invoke returns structured validation error" {
    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{
                .windows = &.{.{ .label = "main", .title = "Main" }},
                .security = .{ .capabilities = &.{"main-desktop"} },
            },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"settings.default"},
    }}).withPermissions(&.{.{
        .identifier = "settings.default",
        .commands = .{ .allow = &.{ settings.CommandNames.get, settings.CommandNames.set } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_settings_err_01", settings.CommandNames.set, "{\"theme\":\"solarized\",\"recentWorkspaces\":[]}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_VALUE_OUT_OF_RANGE"));
}

test "host notes read invoke returns note document" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "---\ntitle: Demo\n---\n# Body\nHello" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_read_01", notes.CommandNames.read, "{\"path\":\"note.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(envelope.value.ok);
    try std.testing.expect(envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "\"path\":\"note.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "\"body\":\"# Body") != null);
}

test "host notes read invoke returns structured note not found error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "NoteGen Desktop",
            .identifier = "com.example.notegen-desktop",
            .version = "0.1.0",
            .build = .{ .frontendDist = "./dist" },
            .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } },
        },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_read_02", notes.CommandNames.read, "{\"path\":\"missing.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_NOT_FOUND"));
}

test "host notes create invoke returns created note document" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_create_01", notes.CommandNames.create, "{\"title\":\"Launch Plan\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(envelope.value.ok);
    try std.testing.expect(envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "launch-plan.md") != null);
}

test "host notes create invoke returns structured already exists error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "# Existing" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_create_02", notes.CommandNames.create, "{\"path\":\"note.md\",\"title\":\"Existing\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_ALREADY_EXISTS"));
}

test "host notes save invoke returns updatedAt and persists body" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "---\ntitle: Demo\n---\n# Old\n" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const save_message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_save_01", notes.CommandNames.save, "{\"path\":\"note.md\",\"body\":\"# Updated\\nBody\"}");
    var save_envelope = try parseResponseEnvelope(std.testing.allocator, save_message);
    defer save_envelope.deinit();
    try std.testing.expect(save_envelope.value.ok);
    try std.testing.expect(save_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, save_envelope.value.data_json.?, "\"updatedAt\":") != null);

    const read_message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_save_02", notes.CommandNames.read, "{\"path\":\"note.md\"}");
    var read_envelope = try parseResponseEnvelope(std.testing.allocator, read_message);
    defer read_envelope.deinit();
    try std.testing.expect(read_envelope.value.ok);
    try std.testing.expect(std.mem.indexOf(u8, read_envelope.value.data_json.?, "# Updated\\nBody") != null);
}

test "host notes save invoke returns structured note not found error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_save_03", notes.CommandNames.save, "{\"path\":\"missing.md\",\"body\":\"# x\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_NOT_FOUND"));
}

test "host notes rename invoke returns renamed path result" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "old.md", .data = "# old" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_rename_01", notes.CommandNames.rename, "{\"path\":\"old.md\",\"nextPath\":\"renamed.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(envelope.value.ok);
    try std.testing.expect(envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "\"previousPath\":\"old.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "\"path\":\"renamed.md\"") != null);
}

test "host notes rename invoke returns structured already exists error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "a.md", .data = "# a" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "b.md", .data = "# b" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_rename_02", notes.CommandNames.rename, "{\"path\":\"a.md\",\"nextPath\":\"b.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_ALREADY_EXISTS"));
}

test "host notes rename invoke returns structured note not found error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_rename_03", notes.CommandNames.rename, "{\"path\":\"missing.md\",\"nextPath\":\"renamed.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_NOT_FOUND"));
}

test "host notes delete invoke returns deleted result" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "trash.md", .data = "# trash" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_delete_01", notes.CommandNames.delete, "{\"path\":\"trash.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(envelope.value.ok);
    try std.testing.expect(envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, envelope.value.data_json.?, "\"deleted\":true") != null);
}

test "host notes delete invoke returns structured note not found error" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime_value, "req_notes_delete_02", notes.CommandNames.delete, "{\"path\":\"missing.md\"}");
    var envelope = try parseResponseEnvelope(std.testing.allocator, message);
    defer envelope.deinit();
    try std.testing.expect(!envelope.value.ok);
    try std.testing.expect(envelope.value.@"error" != null);
    try std.testing.expect(std.mem.eql(u8, envelope.value.@"error".?.code, "VALIDATION_NOTE_NOT_FOUND"));
}

test "host notes lifecycle emits notes index updated events" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{"notes.default"},
    }}).withPermissions(&.{.{
        .identifier = "notes.default",
        .commands = .{ .allow = &.{ notes.CommandNames.list, notes.CommandNames.read, notes.CommandNames.create, notes.CommandNames.save, notes.CommandNames.rename, notes.CommandNames.delete } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    _ = try invokeAndReadLatest(&mock_runtime_value, "req_notes_evt_01", notes.CommandNames.create, "{\"title\":\"Launch Plan\"}");
    _ = try invokeAndReadLatest(&mock_runtime_value, "req_notes_evt_02", notes.CommandNames.save, "{\"path\":\"launch-plan.md\",\"body\":\"# Updated\\nBody\"}");
    _ = try invokeAndReadLatest(&mock_runtime_value, "req_notes_evt_03", notes.CommandNames.rename, "{\"path\":\"launch-plan.md\",\"nextPath\":\"launch-plan-renamed.md\"}");
    _ = try invokeAndReadLatest(&mock_runtime_value, "req_notes_evt_04", notes.CommandNames.delete, "{\"path\":\"launch-plan-renamed.md\"}");

    const main_window = mock_runtime_value.getMockWindow("main").?;
    try std.testing.expectEqual(@as(usize, 8), main_window.emitted_messages.items.len);

    var create_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[0]);
    defer create_event.deinit();
    try std.testing.expectEqualStrings("notes.index.updated", create_event.value.name);
    try std.testing.expect(std.mem.indexOf(u8, create_event.value.payload_json.?, "\"reason\":\"create\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, create_event.value.payload_json.?, "launch-plan.md") != null);

    var save_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[2]);
    defer save_event.deinit();
    try std.testing.expectEqualStrings("notes.index.updated", save_event.value.name);
    try std.testing.expect(std.mem.indexOf(u8, save_event.value.payload_json.?, "\"reason\":\"save\"") != null);

    var rename_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[4]);
    defer rename_event.deinit();
    try std.testing.expectEqualStrings("notes.index.updated", rename_event.value.name);
    try std.testing.expect(std.mem.indexOf(u8, rename_event.value.payload_json.?, "\"reason\":\"rename\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rename_event.value.payload_json.?, "\"previousPath\":\"launch-plan.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rename_event.value.payload_json.?, "launch-plan-renamed.md") != null);

    var delete_event = try parseEventEnvelope(std.testing.allocator, main_window.emitted_messages.items[6]);
    defer delete_event.deinit();
    try std.testing.expectEqualStrings("notes.index.updated", delete_event.value.name);
    try std.testing.expect(std.mem.indexOf(u8, delete_event.value.payload_json.?, "\"reason\":\"delete\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, delete_event.value.payload_json.?, "launch-plan-renamed.md") != null);
}

test "host search invoke returns query hits and rebuild count" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "alpha.md", .data = "---\ntitle: Alpha Note\n---\nAlpha body" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "beta.md", .data = "# Beta\nOther body" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime_value = runtime_mock.init(std.testing.allocator, .{});
    defer mock_runtime_value.deinit();
    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();
    var product_host = try Host.init(std.testing.allocator);
    defer product_host.deinit();
    try product_host.workspace_module.state.setCurrentRoot(root);

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{ .productName = "NoteGen Desktop", .identifier = "com.example.notegen-desktop", .version = "0.1.0", .build = .{ .frontendDist = "./dist" }, .app = .{ .windows = &.{.{ .label = "main", .title = "Main" }}, .security = .{ .capabilities = &.{"main-desktop"} } } },
    }).withRuntime(mock_runtime_value.asRuntime()).withCapabilities(&.{.{
        .identifier = "main-desktop",
        .windows = &.{"main"},
        .origins = &.{"app://local"},
        .permissions = &.{ "search.default", "notes.default" },
    }}).withPermissions(&.{
        .{
        .identifier = "search.default",
        .commands = .{ .allow = &.{ search.CommandNames.query, search.CommandNames.rebuild } },
        },
        .{
            .identifier = "notes.default",
            .commands = .{ .allow = &.{ notes.CommandNames.list } },
        },
    });

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const list_message = try invokeAndReadLatest(&mock_runtime_value, "req_search_00", notes.CommandNames.list, null);
    var list_envelope = try parseResponseEnvelope(std.testing.allocator, list_message);
    defer list_envelope.deinit();
    try std.testing.expect(list_envelope.value.ok);
    try std.testing.expect(list_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, list_envelope.value.data_json.?, "\"title\":\"Alpha Note\"") != null);

    const query_message = try invokeAndReadLatest(&mock_runtime_value, "req_search_01", search.CommandNames.query, "{\"query\":\"alpha\"}");
    var query_envelope = try parseResponseEnvelope(std.testing.allocator, query_message);
    defer query_envelope.deinit();
    try std.testing.expect(query_envelope.value.ok);
    try std.testing.expect(query_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, query_envelope.value.data_json.?, "\"path\":\"alpha.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, query_envelope.value.data_json.?, "\"title\":\"Alpha Note\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, query_envelope.value.data_json.?, "Alpha body") != null);
    try std.testing.expect(std.mem.indexOf(u8, query_envelope.value.data_json.?, "beta.md") == null);

    const rebuild_message = try invokeAndReadLatest(&mock_runtime_value, "req_search_02", search.CommandNames.rebuild, null);
    var rebuild_envelope = try parseResponseEnvelope(std.testing.allocator, rebuild_message);
    defer rebuild_envelope.deinit();
    try std.testing.expect(rebuild_envelope.value.ok);
    try std.testing.expect(rebuild_envelope.value.data_json != null);
    try std.testing.expect(std.mem.indexOf(u8, rebuild_envelope.value.data_json.?, "\"rebuilt\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, rebuild_envelope.value.data_json.?, "\"count\":2") != null);
    try std.testing.expect(std.mem.indexOf(u8, rebuild_envelope.value.data_json.?, "\"strategy\":\"workspace-scan\"") != null);
}
