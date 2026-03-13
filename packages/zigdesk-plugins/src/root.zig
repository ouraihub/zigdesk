const std = @import("std");
const common = @import("common.zig");
const core_mod = @import("zigdesk-core");
const codegen = @import("zigdesk-codegen");
const MockRuntimeType = @import("zigdesk-runtime-native").MockRuntime;

pub const MODULE_NAME = "plugins";

pub const app = @import("app.zig");
pub const window = @import("window.zig");
pub const event = @import("event.zig");
pub const fs = @import("fs.zig");
pub const dialog = @import("dialog.zig");
pub const store = @import("store.zig");
pub const sql = @import("sql.zig");
pub const http = @import("http.zig");
pub const opener = @import("opener.zig");
pub const os = @import("os.zig");

pub const createAppPlugin = app.createAppPlugin;
pub const createWindowPlugin = window.createWindowPlugin;
pub const createEventPlugin = event.createEventPlugin;
pub const createFsPlugin = fs.createFsPlugin;
pub const createDialogPlugin = dialog.createDialogPlugin;
pub const createStorePlugin = store.createStorePlugin;
pub const createSqlPlugin = sql.createSqlPlugin;
pub const createHttpPlugin = http.createHttpPlugin;
pub const createOpenerPlugin = opener.createOpenerPlugin;
pub const createOsPlugin = os.createOsPlugin;

fn invokeAndReadLatest(mock_runtime: *MockRuntimeType, request_id: []const u8, command: []const u8, payload_json: ?[]const u8) ![]const u8 {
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

const StoreBaseDirSetup = struct {
    base_dir: []const u8,

    fn setup(ptr: *anyopaque, context: core_mod.PluginContext) !void {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        try context.state.putValue([]const u8, "plugin.store.base_dir", self.base_dir);
    }
};

test {
    std.testing.refAllDecls(@This());
}

test "plugins root exports first batch p0 plugins" {
    try std.testing.expectEqualStrings("plugins", MODULE_NAME);
}

test "authority e2e allows fs plugin command through app invoke flow" {
    const core = @import("zigdesk-core");
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    const file_path = try std.fs.path.join(std.testing.allocator, &.{ root, "note.txt" });
    defer std.testing.allocator.free(file_path);
    try common.writeFile(file_path, "hello authority");

    const escaped_path = try common.jsonEscape(std.testing.allocator, file_path);
    defer std.testing.allocator.free(escaped_path);
    const allow_pattern = try std.fmt.allocPrint(std.testing.allocator, "{s}/**", .{root});
    defer std.testing.allocator.free(allow_pattern);

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"fs.readWorkspace"},
    }}).withPermissions(&.{.{
        .identifier = "fs.readWorkspace",
        .commands = .{ .allow = &.{"fs.readTextFile"} },
        .scopes = .{ .path = .{ .allow = &.{allow_pattern}, .deny = &.{} } },
    }});
    _ = try builder.withPlugin(createFsPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const payload = try std.fmt.allocPrint(std.testing.allocator, "{{\"path\":\"{s}\"}}", .{escaped_path});
    defer std.testing.allocator.free(payload);

    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_fs_01",
    }, .{
        .id = "req_fs_01",
        .command = "fs.readTextFile",
        .payload_json = payload,
    });

    const mock_window = mock_runtime.getMockWindow("main").?;
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "hello authority") != null);
}

test "authority e2e denies plugin command when permission is missing" {
    const core = @import("zigdesk-core");
    const mock = @import("zigdesk-runtime-native").MockRuntime;

    var mock_runtime = mock.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"window.default"},
    }}).withPermissions(&.{.{
        .identifier = "window.default",
        .commands = .{ .allow = &.{ "window.show", "window.hide", "window.focus", "window.minimize", "window.maximize", "window.getCurrent", "window.list" } },
    }});
    _ = try builder.withPlugin(createWindowPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    try mock_runtime.simulateFrontendInvoke(.{
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .request_id = "req_window_01",
    }, .{
        .id = "req_window_01",
        .command = "window.setTitle",
        .payload_json = "{\"title\":\"Denied\"}",
    });

    const mock_window = mock_runtime.getMockWindow("main").?;
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "\"ok\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, mock_window.latestEmittedMessage().?, "AUTHORITY_DENIED") != null);
}

test "authority e2e allows http plugin command within url scope" {
    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "http.default",
        .commands = .{ .allow = &.{"http.request"} },
        .scopes = .{ .url = .{ .allow = &.{"https://api.example.com"}, .deny = &.{"https://blocked.example.com"} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"http.default"},
    }}).withPermissions(permissions[0..]);
    _ = try builder.withPlugin(createHttpPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime, "req_http_allow_01", "http.request", "{\"url\":\"https://api.example.com/v1/ping\",\"method\":\"POST\"}");
    try std.testing.expect(std.mem.indexOf(u8, message, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, message, "POST") != null);
}

test "authority e2e denies http plugin command outside url scope" {
    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "http.default",
        .commands = .{ .allow = &.{"http.request"} },
        .scopes = .{ .url = .{ .allow = &.{"https://*.example.com"}, .deny = &.{"https://blocked.example.com"} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"http.default"},
    }}).withPermissions(permissions[0..]);
    _ = try builder.withPlugin(createHttpPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime, "req_http_deny_01", "http.request", "{\"url\":\"https://blocked.example.com/internal\"}");
    try std.testing.expect(std.mem.indexOf(u8, message, "\"ok\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, message, "AUTHORITY_DENIED") != null);
}

test "authority e2e allows sql query within connection scope" {
    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "sql.default",
        .commands = .{ .allow = &.{ "sql.open", "sql.close", "sql.query", "sql.execute" } },
        .scopes = .{ .connection = .{ .allow = &.{"sqlite:app.db"}, .deny = &.{} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"sql.default"},
    }}).withPermissions(permissions[0..]);
    _ = try builder.withPlugin(createSqlPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const open_message = try invokeAndReadLatest(&mock_runtime, "req_sql_open_01", "sql.open", "{\"connection\":\"sqlite:app.db\"}");
    try std.testing.expect(std.mem.indexOf(u8, open_message, "\"ok\":true") != null);

    const query_message = try invokeAndReadLatest(&mock_runtime, "req_sql_query_01", "sql.query", "{\"connection\":\"sqlite:app.db\",\"query\":\"select 1\"}");
    try std.testing.expect(std.mem.indexOf(u8, query_message, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, query_message, "rows") != null);
}

test "authority e2e denies sql query outside connection scope" {
    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "sql.default",
        .commands = .{ .allow = &.{ "sql.open", "sql.close", "sql.query", "sql.execute" } },
        .scopes = .{ .connection = .{ .allow = &.{"sqlite:main.db"}, .deny = &.{"sqlite:secret.db"} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"sql.default"},
    }}).withPermissions(permissions[0..]);
    _ = try builder.withPlugin(createSqlPlugin());

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime, "req_sql_deny_01", "sql.query", "{\"connection\":\"sqlite:secret.db\",\"query\":\"select 1\"}");
    try std.testing.expect(std.mem.indexOf(u8, message, "\"ok\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, message, "AUTHORITY_DENIED") != null);
}

test "authority e2e allows store commands within store scope" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "store.default",
        .commands = .{ .allow = &.{ "store.get", "store.set", "store.delete", "store.clear", "store.save", "store.load" } },
        .scopes = .{ .storeName = .{ .allow = &.{"settings"}, .deny = &.{"secrets"} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"store.default"},
    }}).withPermissions(permissions[0..]);
    var store_plugin = createStorePlugin();
    var setup = StoreBaseDirSetup{ .base_dir = root };
    store_plugin.hooks = .{ .setup = .{ .ptr = @ptrCast(&setup), .call = StoreBaseDirSetup.setup } };
    _ = try builder.withPlugin(store_plugin);

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const set_message = try invokeAndReadLatest(&mock_runtime, "req_store_set_01", "store.set", "{\"storeName\":\"settings\",\"key\":\"theme\",\"value_json\":\"\\\"light\\\"\"}");
    try std.testing.expect(std.mem.indexOf(u8, set_message, "\"ok\":true") != null);

    const get_message = try invokeAndReadLatest(&mock_runtime, "req_store_get_01", "store.get", "{\"storeName\":\"settings\",\"key\":\"theme\"}");
    try std.testing.expect(std.mem.indexOf(u8, get_message, "\"ok\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, get_message, "light") != null);
}

test "authority e2e denies store command outside store scope" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var mock_runtime = MockRuntimeType.init(std.testing.allocator, .{});
    defer mock_runtime.deinit();

    var builder = core_mod.AppBuilder.init(std.testing.allocator);
    defer builder.deinit();

    const permissions = [_]codegen.Permission{.{
        .identifier = "store.default",
        .commands = .{ .allow = &.{ "store.get", "store.set", "store.delete", "store.clear", "store.save", "store.load" } },
        .scopes = .{ .storeName = .{ .allow = &.{"settings"}, .deny = &.{"secrets"} } },
    }};
    _ = builder.withManifest(.{
        .platform = .windows,
        .value = .{
            .productName = "Plugin E2E",
            .identifier = "com.example.e2e",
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
        .permissions = &.{"store.default"},
    }}).withPermissions(permissions[0..]);
    var store_plugin = createStorePlugin();
    var setup = StoreBaseDirSetup{ .base_dir = root };
    store_plugin.hooks = .{ .setup = .{ .ptr = @ptrCast(&setup), .call = StoreBaseDirSetup.setup } };
    _ = try builder.withPlugin(store_plugin);

    var app_value = try builder.build();
    defer app_value.deinit();
    try app_value.run();

    const message = try invokeAndReadLatest(&mock_runtime, "req_store_deny_01", "store.get", "{\"storeName\":\"secrets\",\"key\":\"token\"}");
    try std.testing.expect(std.mem.indexOf(u8, message, "\"ok\":false") != null);
    try std.testing.expect(std.mem.indexOf(u8, message, "AUTHORITY_DENIED") != null);
}
