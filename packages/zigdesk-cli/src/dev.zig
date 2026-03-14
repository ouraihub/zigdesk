const std = @import("std");
const codegen = @import("zigdesk-codegen");
const project = @import("project.zig");

pub const DevReport = struct {
    allocator: std.mem.Allocator,
    generated_dir: []u8,
    types_dir: []u8,
    session_file: []u8,
    dev_url: []u8,
    instructions_file: []u8,
    frontend_helper_cmd: ?[]u8 = null,
    frontend_helper_sh: ?[]u8 = null,
    host_helper_cmd: ?[]u8 = null,
    host_helper_sh: ?[]u8 = null,
    host_run_command: ?[]u8 = null,

    pub fn deinit(self: *DevReport) void {
        self.allocator.free(self.generated_dir);
        self.allocator.free(self.types_dir);
        self.allocator.free(self.session_file);
        self.allocator.free(self.dev_url);
        self.allocator.free(self.instructions_file);
        if (self.frontend_helper_cmd) |value| self.allocator.free(value);
        if (self.frontend_helper_sh) |value| self.allocator.free(value);
        if (self.host_helper_cmd) |value| self.allocator.free(value);
        if (self.host_helper_sh) |value| self.allocator.free(value);
        if (self.host_run_command) |value| self.allocator.free(value);
    }
};

const KnownHostRun = struct {
    workspace_root: []u8,
    command: []const u8,

    fn deinit(self: *const @This(), allocator: std.mem.Allocator) void {
        allocator.free(self.workspace_root);
    }
};

pub fn runDev(allocator: std.mem.Allocator, project_dir: []const u8, writer: anytype) !DevReport {
    var out = writer;
    var loaded = try project.loadProject(allocator, project_dir);
    defer loaded.deinit();

    const dev_url = loaded.resolved_manifest.value.build.devUrl orelse return error.MissingDevUrl;
    _ = try std.Uri.parse(dev_url);

    var outputs = try codegen.generateResolvedOutputs(
        allocator,
        loaded.resolved_manifest,
        &loaded.loaded_capabilities,
        &loaded.loaded_permissions,
    );
    defer outputs.deinit();

    const generated_dir = try project.joinProjectPath(allocator, project_dir, &.{ ".zigdesk", "generated" });
    errdefer allocator.free(generated_dir);
    try codegen.writeResolvedOutputs(generated_dir, &outputs);

    const types_dir = try project.joinProjectPath(allocator, project_dir, &.{ "src", "generated" });
    errdefer allocator.free(types_dir);
    const types = try codegen.generateTypeDefinitions(allocator);
    defer allocator.free(types);
    try codegen.writeTypeDefinitions(types_dir, types);

    const dev_dir = try project.joinProjectPath(allocator, project_dir, &.{ "target", "zigdesk", "dev" });
    defer allocator.free(dev_dir);
    var dev_handle = try project.ensureProjectDir(dev_dir);
    defer dev_handle.close();

    const before_dev_json = if (loaded.resolved_manifest.value.build.beforeDevCommand) |command|
        try std.fmt.allocPrint(allocator, "\"{s}\"", .{command})
    else
        try allocator.dupe(u8, "null");
    defer allocator.free(before_dev_json);
    const session_json = try std.fmt.allocPrint(allocator,
        \\{{
        \\  "devUrl": "{s}",
        \\  "beforeDevCommand": {s},
        \\  "status": "ready"
        \\}}
    , .{ dev_url, before_dev_json });
    defer allocator.free(session_json);

    try dev_handle.writeFile(.{ .sub_path = "session.json", .data = session_json });

    const session_file = try project.joinProjectPath(allocator, dev_dir, &.{"session.json"});
    errdefer allocator.free(session_file);

    var frontend_helper_cmd: ?[]u8 = null;
    errdefer if (frontend_helper_cmd) |value| allocator.free(value);
    var frontend_helper_sh: ?[]u8 = null;
    errdefer if (frontend_helper_sh) |value| allocator.free(value);
    var host_helper_cmd: ?[]u8 = null;
    errdefer if (host_helper_cmd) |value| allocator.free(value);
    var host_helper_sh: ?[]u8 = null;
    errdefer if (host_helper_sh) |value| allocator.free(value);
    var host_run_command: ?[]u8 = null;
    errdefer if (host_run_command) |value| allocator.free(value);

    if (loaded.resolved_manifest.value.build.beforeDevCommand) |command| {
        const cmd_script = try std.fmt.allocPrint(allocator,
            "@echo off\r\n" ++
                "cd /d \"{s}\"\r\n" ++
                "{s}\r\n",
            .{ project_dir, command },
        );
        defer allocator.free(cmd_script);
        try dev_handle.writeFile(.{ .sub_path = "start-frontend.cmd", .data = cmd_script });
        frontend_helper_cmd = try project.joinProjectPath(allocator, dev_dir, &.{"start-frontend.cmd"});

        const sh_script = try std.fmt.allocPrint(allocator,
            "#!/usr/bin/env sh\n" ++
                "cd \"{s}\"\n" ++
                "{s}\n",
            .{ project_dir, command },
        );
        defer allocator.free(sh_script);
        try dev_handle.writeFile(.{ .sub_path = "start-frontend.sh", .data = sh_script });
        frontend_helper_sh = try project.joinProjectPath(allocator, dev_dir, &.{"start-frontend.sh"});
    }

    if (try resolveKnownHostRun(allocator, project_dir)) |known_host_run| {
        defer known_host_run.deinit(allocator);

        host_run_command = try allocator.dupe(u8, known_host_run.command);

        const host_cmd_script = try std.fmt.allocPrint(allocator,
            "@echo off\r\n" ++
                "cd /d \"{s}\"\r\n" ++
                "{s}\r\n",
            .{ known_host_run.workspace_root, known_host_run.command },
        );
        defer allocator.free(host_cmd_script);
        try dev_handle.writeFile(.{ .sub_path = "start-host.cmd", .data = host_cmd_script });
        host_helper_cmd = try project.joinProjectPath(allocator, dev_dir, &.{"start-host.cmd"});

        const host_sh_script = try std.fmt.allocPrint(allocator,
            "#!/usr/bin/env sh\n" ++
                "cd \"{s}\"\n" ++
                "{s}\n",
            .{ known_host_run.workspace_root, known_host_run.command },
        );
        defer allocator.free(host_sh_script);
        try dev_handle.writeFile(.{ .sub_path = "start-host.sh", .data = host_sh_script });
        host_helper_sh = try project.joinProjectPath(allocator, dev_dir, &.{"start-host.sh"});
    }

    const instructions = try std.fmt.allocPrint(allocator,
        "zigdesk dev helper\n" ++
            "\n" ++
            "projectDir: {s}\n" ++
            "devUrl: {s}\n" ++
            "sessionFile: {s}\n" ++
            "\n" ++
            "frontend:\n" ++
            "  beforeDevCommand: {s}\n" ++
            "  helperCmd: {s}\n" ++
            "  helperSh: {s}\n" ++
            "\n" ++
            "host:\n" ++
            "  command: {s}\n" ++
            "  helperCmd: {s}\n" ++
            "  helperSh: {s}\n" ++
            "{s}",
        .{
            project_dir,
            dev_url,
            session_file,
            loaded.resolved_manifest.value.build.beforeDevCommand orelse "<none>",
            if (frontend_helper_cmd) |_| "start-frontend.cmd" else "<none>",
            if (frontend_helper_sh) |_| "start-frontend.sh" else "<none>",
            host_run_command orelse "<none>",
            if (host_helper_cmd) |_| "start-host.cmd" else "<none>",
            if (host_helper_sh) |_| "start-host.sh" else "<none>",
            if (host_run_command != null)
                "  Start the frontend dev server, then use the host helper to launch the repo-integrated host run step.\n"
            else
                "  No repo-integrated host launcher is known for this project yet. Start the frontend dev server, then launch your host separately.\n",
        },
    );
    defer allocator.free(instructions);
    try dev_handle.writeFile(.{ .sub_path = "README.txt", .data = instructions });

    const instructions_file = try project.joinProjectPath(allocator, dev_dir, &.{"README.txt"});
    errdefer allocator.free(instructions_file);

    try out.print("[codegen] ok -> {s}\n", .{generated_dir});
    try out.print("[frontend] devUrl={s}\n", .{dev_url});
    if (loaded.resolved_manifest.value.build.beforeDevCommand) |command| {
        try out.print("[frontend] beforeDevCommand={s}\n", .{command});
    }
    try out.print("[host-build] ready -> {s}\n", .{dev_dir});
    if (frontend_helper_cmd) |value| {
        try out.print("[frontend] helper-cmd={s}\n", .{value});
    }
    if (frontend_helper_sh) |value| {
        try out.print("[frontend] helper-sh={s}\n", .{value});
    }
    try out.print("[dev-help] {s}\n", .{instructions_file});
    if (host_run_command) |value| {
        try out.print("[host-run] command={s}\n", .{value});
    }
    if (host_helper_cmd) |value| {
        try out.print("[host-run] helper-cmd={s}\n", .{value});
    }
    if (host_helper_sh) |value| {
        try out.print("[host-run] helper-sh={s}\n", .{value});
    }
    if (host_run_command == null) {
        try out.writeAll("[host-run] manual -> no known repo-integrated host launcher; use README/project run step\n");
    }

    return .{
        .allocator = allocator,
        .generated_dir = generated_dir,
        .types_dir = types_dir,
        .session_file = session_file,
        .dev_url = try allocator.dupe(u8, dev_url),
        .instructions_file = instructions_file,
        .frontend_helper_cmd = frontend_helper_cmd,
        .frontend_helper_sh = frontend_helper_sh,
        .host_helper_cmd = host_helper_cmd,
        .host_helper_sh = host_helper_sh,
        .host_run_command = host_run_command,
    };
}

fn resolveKnownHostRun(allocator: std.mem.Allocator, project_dir: []const u8) !?KnownHostRun {
    const absolute_project_dir = try std.fs.cwd().realpathAlloc(allocator, project_dir);
    defer allocator.free(absolute_project_dir);

    const normalized_project_dir = try normalizePathForMatch(allocator, absolute_project_dir);
    defer allocator.free(normalized_project_dir);

    if (pathMatchesProjectSuffix(normalized_project_dir, "apps/notegen-desktop")) {
        return .{
            .workspace_root = try findWorkspaceRoot(allocator, absolute_project_dir),
            .command = "zig build run-notegen-desktop-prototype",
        };
    }

    return null;
}

fn normalizePathForMatch(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    const normalized = try allocator.dupe(u8, path);
    for (normalized) |*byte| {
        if (byte.* == '\\') byte.* = '/';
    }
    return normalized;
}

fn pathMatchesProjectSuffix(normalized_path: []const u8, suffix: []const u8) bool {
    const trimmed_path = std.mem.trimRight(u8, normalized_path, "/");
    if (std.mem.eql(u8, trimmed_path, suffix)) return true;
    if (!std.mem.endsWith(u8, trimmed_path, suffix)) return false;
    if (trimmed_path.len == suffix.len) return true;
    return trimmed_path[trimmed_path.len - suffix.len - 1] == '/';
}

fn findWorkspaceRoot(allocator: std.mem.Allocator, absolute_project_dir: []const u8) ![]u8 {
    var current = try allocator.dupe(u8, absolute_project_dir);
    errdefer allocator.free(current);

    while (true) {
        const build_file = try std.fs.path.join(allocator, &.{ current, "build.zig" });
        const has_build_file = project.fileExists(build_file);
        allocator.free(build_file);
        if (has_build_file) return current;

        const parent = std.fs.path.dirname(current) orelse break;
        if (std.mem.eql(u8, parent, current)) break;

        const next = try allocator.dupe(u8, parent);
        allocator.free(current);
        current = next;
    }

    allocator.free(current);
    return error.KnownHostRunWorkspaceRootNotFound;
}

test "dev writes session report and generated files" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makeDir("sample");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "sample");
    defer std.testing.allocator.free(root);

    var init_output: std.ArrayListUnmanaged(u8) = .empty;
    defer init_output.deinit(std.testing.allocator);
    try @import("init.zig").runInit(std.testing.allocator, root, .vanilla_ts, init_output.writer(std.testing.allocator));

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(std.testing.allocator);

    var report = try runDev(std.testing.allocator, root, output.writer(std.testing.allocator));
    defer report.deinit();

    try std.testing.expect(project.fileExists(report.session_file));
    try std.testing.expect(project.fileExists(report.instructions_file));
    try std.testing.expect(report.frontend_helper_cmd != null);
    try std.testing.expect(report.frontend_helper_sh != null);
    try std.testing.expect(report.host_helper_cmd == null);
    try std.testing.expect(report.host_helper_sh == null);
    try std.testing.expect(report.host_run_command == null);
    try std.testing.expect(project.fileExists(report.frontend_helper_cmd.?));
    try std.testing.expect(project.fileExists(report.frontend_helper_sh.?));
    try std.testing.expect(std.mem.indexOf(u8, output.items, "[frontend] devUrl=") != null);
    try std.testing.expect(std.mem.indexOf(u8, output.items, "[host-run] manual") != null);
}

test "dev writes repo-integrated host helper when known run step exists" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(.{ .sub_path = "build.zig", .data = "pub fn build(_: *anyopaque) void {}\n" });
    try tmp_dir.dir.makePath("apps/notegen-desktop");
    try tmp_dir.dir.writeFile(.{ .sub_path = "apps/notegen-desktop/zigdesk.json", .data =
        \\{
        \\  "productName": "NoteGen Desktop",
        \\  "identifier": "com.example.notegen-desktop",
        \\  "version": "0.1.0",
        \\  "build": {
        \\    "frontendDist": "./dist",
        \\    "devUrl": "http://localhost:5173",
        \\    "beforeDevCommand": "pnpm dev"
        \\  },
        \\  "app": {
        \\    "windows": [{ "label": "main", "title": "Main" }],
        \\    "security": { "capabilities": ["main-desktop"] }
        \\  }
        \\}
    });

    const project_root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "apps/notegen-desktop");
    defer std.testing.allocator.free(project_root);

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(std.testing.allocator);

    var report = try runDev(std.testing.allocator, project_root, output.writer(std.testing.allocator));
    defer report.deinit();

    try std.testing.expect(report.host_helper_cmd != null);
    try std.testing.expect(report.host_helper_sh != null);
    try std.testing.expect(report.host_run_command != null);
    try std.testing.expectEqualStrings("zig build run-notegen-desktop-prototype", report.host_run_command.?);
    try std.testing.expect(project.fileExists(report.host_helper_cmd.?));
    try std.testing.expect(project.fileExists(report.host_helper_sh.?));
    try std.testing.expect(std.mem.indexOf(u8, output.items, "[host-run] helper-cmd=") != null);
    try std.testing.expect(std.mem.indexOf(u8, output.items, "run-notegen-desktop-prototype") != null);
}
