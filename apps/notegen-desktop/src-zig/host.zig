const std = @import("std");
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

const TestErrorPayload = struct {
    code: []const u8,
    message: []const u8,
    retryable: ?bool = null,
    details_json: ?[]const u8 = null,
};

const TestResponseEnvelope = struct {
    id: []const u8,
    kind: []const u8,
    ok: bool,
    data_json: ?[]const u8 = null,
    @"error": ?TestErrorPayload = null,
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
        try self.workspace_module.registerCommands(builder);
        try self.notes_module.registerCommands(builder);
        try self.settings_module.registerCommands(builder);

        var store_plugin = plugins.createStorePlugin();
        store_plugin.hooks = .{ .setup = .{ .ptr = @ptrCast(&self.store_base_dir_setup), .call = StoreBaseDirSetup.setup } };
        _ = try builder.withPlugin(store_plugin);
    }
};

pub fn run(allocator: std.mem.Allocator) !void {
    const manifest_source = try std.fs.cwd().readFileAlloc(allocator, manifest_file, 256 * 1024);
    defer allocator.free(manifest_source);

    var parsed_manifest = try codegen.parseManifest(allocator, manifest_source);
    defer parsed_manifest.deinit();

    var resolved_manifest = codegen.resolveManifestForPlatform(parsed_manifest.value, .{}, .windows);

    var loaded_capabilities = try codegen.loadCapabilitiesFromDir(allocator, capabilities_dir);
    defer loaded_capabilities.deinit();

    var loaded_permissions = try codegen.loadPermissionsFromDir(allocator, permissions_dir);
    defer loaded_permissions.deinit();

    const frontend_dist = try std.fs.path.join(allocator, &.{ project_root, "dist" });
    defer allocator.free(frontend_dist);
    resolved_manifest.value.build.frontendDist = frontend_dist;

    var runtime = runtime_native.WindowsRuntime.init(allocator, .{});
    defer runtime.deinit();

    if (runtime.create_environment_proc == null) {
        std.debug.print("[notegen prototype] WebView2 environment entry unavailable (backend={s})\n", .{runtime.backendName()});
        return error.WebView2Unavailable;
    }

    var product_host = try Host.init(allocator);
    defer product_host.deinit();

    var builder = core.AppBuilder.init(allocator);
    defer builder.deinit();

    _ = builder.withManifest(resolved_manifest)
        .withRuntime(runtime.asRuntime())
        .withCapabilities(loaded_capabilities.slice())
        .withPermissions(loaded_permissions.slice());

    try product_host.configureBuilder(&builder);

    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app = try builder.build();
    defer app.deinit();

    std.debug.print("[notegen prototype] launching bundled window\n", .{});
    try app.run();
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
        .commands = .{ .allow = &.{ workspace.CommandNames.select_root, workspace.CommandNames.get_current } },
    }});

    try product_host.configureBuilder(&builder);
    _ = try builder.withPlugin(plugins.createAppPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const select_message = try invokeAndReadLatest(&mock_runtime_value, "req_workspace_01", workspace.CommandNames.select_root, payload);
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
