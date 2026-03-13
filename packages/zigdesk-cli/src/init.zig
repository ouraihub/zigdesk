const std = @import("std");
const project = @import("project.zig");

pub const TemplateKind = enum {
    vanilla_ts,
    svelte_ts,

    pub fn fromText(value: []const u8) TemplateKind {
        if (std.mem.eql(u8, value, "svelte-ts")) return .svelte_ts;
        return .vanilla_ts;
    }

    pub fn asText(self: TemplateKind) []const u8 {
        return switch (self) {
            .vanilla_ts => "vanilla-ts",
            .svelte_ts => "svelte-ts",
        };
    }
};

pub fn runInit(allocator: std.mem.Allocator, project_dir: []const u8, template: TemplateKind, writer: anytype) !void {
    var out = writer;
    var dir = try project.ensureProjectDir(project_dir);
    defer dir.close();

    const manifest_path = try project.joinProjectPath(allocator, project_dir, &.{"zigdesk.json"});
    defer allocator.free(manifest_path);
    if (project.fileExists(manifest_path)) {
        return error.ProjectAlreadyInitialized;
    }

    try dir.makePath("capabilities");
    try dir.makePath("permissions");
    try dir.makePath("src-zig");
    try dir.makePath("src");
    try dir.makePath("dist");

    const project_name = deriveProjectName(project_dir);
    const slug = try sanitizeSlug(allocator, project_name);
    defer allocator.free(slug);
    const identifier = try std.fmt.allocPrint(allocator, "com.example.{s}", .{slug});
    defer allocator.free(identifier);

    const manifest_contents = try std.fmt.allocPrint(allocator,
        \\{{
        \\  "productName": "{s}",
        \\  "identifier": "{s}",
        \\  "version": "0.1.0",
        \\  "build": {{
        \\    "frontendDist": "./dist",
        \\    "devUrl": "http://localhost:5173",
        \\    "beforeDevCommand": "pnpm dev",
        \\    "beforeBuildCommand": "pnpm build"
        \\  }},
        \\  "app": {{
        \\    "windows": [{{ "label": "main", "title": "{s}" }}],
        \\    "security": {{ "capabilities": ["main-desktop"] }}
        \\  }},
        \\  "plugins": {{}},
        \\  "bundle": {{
        \\    "active": true,
        \\    "targets": ["dir"]
        \\  }}
        \\}}
    , .{ project_name, identifier, project_name });
    defer allocator.free(manifest_contents);

    try dir.writeFile(.{ .sub_path = "zigdesk.json", .data = manifest_contents });

    try dir.writeFile(.{ .sub_path = "capabilities/main-desktop.json", .data = 
        \\{
        \\  "identifier": "main-desktop",
        \\  "windows": ["main"],
        \\  "platforms": ["windows", "macos", "linux"],
        \\  "origins": ["app://local"],
        \\  "permissions": ["app.default"]
        \\}
    });

    try dir.writeFile(.{ .sub_path = "permissions/app.default.json", .data = 
        \\{
        \\  "identifier": "app.default",
        \\  "commands": {
        \\    "allow": ["app.getMetadata"]
        \\  }
        \\}
    });

    try dir.writeFile(.{ .sub_path = "src-zig/main.zig", .data = 
        \\const std = @import("std");
        \\
        \\pub fn main() !void {
        \\    std.debug.print("zigdesk host placeholder\n", .{});
        \\}
    });

    try dir.writeFile(.{ .sub_path = "index.html", .data = 
        \\<!doctype html>
        \\<html lang="en">
        \\  <head>
        \\    <meta charset="UTF-8" />
        \\    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        \\    <title>zigdesk app</title>
        \\  </head>
        \\  <body>
        \\    <div id="app"></div>
        \\    <script type="module" src="/src/main.ts"></script>
        \\  </body>
        \\</html>
    });

    if (template == .svelte_ts) {
        try dir.writeFile(.{ .sub_path = "src/App.svelte", .data = 
            \\<script lang="ts">
            \\  const title = 'zigdesk svelte app'
            \\</script>
            \\<main>
            \\  <h1>{title}</h1>
            \\</main>
        });
        try dir.writeFile(.{ .sub_path = "src/main.ts", .data = 
            \\import App from './App.svelte'
            \\
            \\const app = new App({
            \\  target: document.getElementById('app')!,
            \\})
            \\
            \\export default app
        });
    } else {
        try dir.writeFile(.{ .sub_path = "src/main.ts", .data = 
            \\const app = document.getElementById('app')
            \\if (app) {
            \\  app.textContent = 'zigdesk vanilla app'
            \\}
        });
    }

    const package_json = try std.fmt.allocPrint(allocator,
        \\{{
        \\  "name": "{s}",
        \\  "private": true,
        \\  "version": "0.1.0",
        \\  "scripts": {{
        \\    "dev": "vite",
        \\    "build": "vite build"
        \\  }},
        \\  "zigdeskTemplate": "{s}"
        \\}}
    , .{ slug, template.asText() });
    defer allocator.free(package_json);
    try dir.writeFile(.{ .sub_path = "package.json", .data = package_json });

    try dir.writeFile(.{ .sub_path = "tsconfig.json", .data = 
        \\{
        \\  "compilerOptions": {
        \\    "target": "ES2020",
        \\    "module": "ESNext",
        \\    "moduleResolution": "Bundler",
        \\    "strict": true
        \\  }
        \\}
    });

    try dir.writeFile(.{ .sub_path = "dist/index.html", .data = "<div id=\"app\">build placeholder</div>" });

    try out.print("[init] created project at {s} with template {s}\n", .{ project_dir, template.asText() });
}

fn deriveProjectName(project_dir: []const u8) []const u8 {
    const base = std.fs.path.basename(project_dir);
    if (base.len == 0 or std.mem.eql(u8, base, ".")) return "zigdesk-app";
    return base;
}

fn sanitizeSlug(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    for (input) |ch| {
        if (std.ascii.isAlphanumeric(ch)) {
            try buffer.append(allocator, std.ascii.toLower(ch));
        } else if (buffer.items.len == 0 or buffer.items[buffer.items.len - 1] != '-') {
            try buffer.append(allocator, '-');
        }
    }

    while (buffer.items.len > 0 and buffer.items[buffer.items.len - 1] == '-') {
        _ = buffer.pop();
    }

    if (buffer.items.len == 0) {
        try buffer.appendSlice(allocator, "app");
    }

    return buffer.toOwnedSlice(allocator);
}

test "init creates minimal vanilla project skeleton" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makeDir("sample");

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, "sample");
    defer std.testing.allocator.free(root);

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(std.testing.allocator);

    try runInit(std.testing.allocator, root, .vanilla_ts, output.writer(std.testing.allocator));

    const manifest_path = try project.joinProjectPath(std.testing.allocator, root, &.{"zigdesk.json"});
    defer std.testing.allocator.free(manifest_path);
    const main_ts_path = try project.joinProjectPath(std.testing.allocator, root, &.{ "src", "main.ts" });
    defer std.testing.allocator.free(main_ts_path);
    const capabilities_path = try project.joinProjectPath(std.testing.allocator, root, &.{"capabilities"});
    defer std.testing.allocator.free(capabilities_path);

    try std.testing.expect(project.fileExists(manifest_path));
    try std.testing.expect(project.fileExists(main_ts_path));
    try std.testing.expect(project.dirExists(capabilities_path));
}
