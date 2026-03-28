const std = @import("std");

pub const Platform = enum {
    windows,
    macos,
    linux,

    pub fn asText(self: Platform) []const u8 {
        return switch (self) {
            .windows => "windows",
            .macos => "macos",
            .linux => "linux",
        };
    }
};

pub const BuildConfig = struct {
    frontendDist: []const u8,
    hostBinary: ?[]const u8 = null,
    devUrl: ?[]const u8 = null,
    beforeDevCommand: ?[]const u8 = null,
    beforeBuildCommand: ?[]const u8 = null,
};

pub const BuildPatch = struct {
    frontendDist: ?[]const u8 = null,
    hostBinary: ?[]const u8 = null,
    devUrl: ?[]const u8 = null,
    beforeDevCommand: ?[]const u8 = null,
    beforeBuildCommand: ?[]const u8 = null,
};

pub const WindowConfig = struct {
    label: []const u8,
    title: []const u8,
    width: u32 = 1280,
    height: u32 = 800,
    resizable: bool = true,
    visible: bool = true,
};

pub const SecurityConfig = struct {
    csp: ?[]const u8 = null,
    headers: ?std.json.Value = null,
    capabilities: []const []const u8 = &.{},
};

pub const SecurityPatch = struct {
    csp: ?[]const u8 = null,
    headers: ?std.json.Value = null,
    capabilities: ?[]const []const u8 = null,
};

pub const AppConfig = struct {
    windows: []const WindowConfig,
    security: SecurityConfig = .{},
};

pub const AppPatch = struct {
    windows: ?[]const WindowConfig = null,
    security: ?SecurityPatch = null,
};

pub const BundleUpdaterConfig = struct {
    url: ?[]const u8 = null,
    signature: ?[]const u8 = null,
    checksum: ?[]const u8 = null,
};

pub const BundleUpdaterPatch = struct {
    url: ?[]const u8 = null,
    signature: ?[]const u8 = null,
    checksum: ?[]const u8 = null,
};

pub const BundleConfig = struct {
    active: bool = false,
    targets: []const []const u8 = &.{},
    updater: ?BundleUpdaterConfig = null,
};

pub const BundlePatch = struct {
    active: ?bool = null,
    targets: ?[]const []const u8 = null,
    updater: ?BundleUpdaterPatch = null,
};

pub const Manifest = struct {
    productName: []const u8,
    identifier: []const u8,
    version: []const u8,
    build: BuildConfig,
    app: AppConfig,
    plugins: ?std.json.Value = null,
    bundle: ?BundleConfig = null,
};

pub const ManifestPatch = struct {
    productName: ?[]const u8 = null,
    identifier: ?[]const u8 = null,
    version: ?[]const u8 = null,
    build: ?BuildPatch = null,
    app: ?AppPatch = null,
    plugins: ?std.json.Value = null,
    bundle: ?BundlePatch = null,
};

pub const ResolvedManifest = struct {
    value: Manifest,
    platform: ?Platform = null,
};

pub const ParsedManifest = std.json.Parsed(Manifest);
pub const ParsedManifestPatch = std.json.Parsed(ManifestPatch);

pub fn parseManifest(allocator: std.mem.Allocator, source: []const u8) !ParsedManifest {
    return std.json.parseFromSlice(Manifest, allocator, source, .{});
}

pub fn parseManifestPatch(allocator: std.mem.Allocator, source: []const u8) !ParsedManifestPatch {
    return std.json.parseFromSlice(ManifestPatch, allocator, source, .{});
}

pub fn mergeManifest(base: Manifest, patch: ManifestPatch) Manifest {
    return .{
        .productName = patch.productName orelse base.productName,
        .identifier = patch.identifier orelse base.identifier,
        .version = patch.version orelse base.version,
        .build = mergeBuildConfig(base.build, patch.build),
        .app = mergeAppConfig(base.app, patch.app),
        .plugins = if (patch.plugins) |plugins| plugins else base.plugins,
        .bundle = mergeBundleConfig(base.bundle, patch.bundle),
    };
}

pub fn resolveManifestForPlatform(base: Manifest, patch: ManifestPatch, platform: Platform) ResolvedManifest {
    return .{
        .value = mergeManifest(base, patch),
        .platform = platform,
    };
}

fn mergeBuildConfig(base: BuildConfig, patch: ?BuildPatch) BuildConfig {
    if (patch) |value| {
        return .{
            .frontendDist = value.frontendDist orelse base.frontendDist,
            .hostBinary = if (value.hostBinary) |path| path else base.hostBinary,
            .devUrl = if (value.devUrl) |dev_url| dev_url else base.devUrl,
            .beforeDevCommand = if (value.beforeDevCommand) |command| command else base.beforeDevCommand,
            .beforeBuildCommand = if (value.beforeBuildCommand) |command| command else base.beforeBuildCommand,
        };
    }

    return base;
}

fn mergeSecurityConfig(base: SecurityConfig, patch: ?SecurityPatch) SecurityConfig {
    if (patch) |value| {
        return .{
            .csp = if (value.csp) |csp| csp else base.csp,
            .headers = if (value.headers) |headers| headers else base.headers,
            .capabilities = if (value.capabilities) |capabilities| capabilities else base.capabilities,
        };
    }

    return base;
}

fn mergeAppConfig(base: AppConfig, patch: ?AppPatch) AppConfig {
    if (patch) |value| {
        return .{
            .windows = value.windows orelse base.windows,
            .security = mergeSecurityConfig(base.security, value.security),
        };
    }

    return base;
}

fn mergeBundleConfig(base: ?BundleConfig, patch: ?BundlePatch) ?BundleConfig {
    if (patch) |value| {
        const current = base orelse BundleConfig{};
        return .{
            .active = value.active orelse current.active,
            .targets = value.targets orelse current.targets,
            .updater = mergeBundleUpdaterConfig(current.updater, value.updater),
        };
    }

    return base;
}

fn mergeBundleUpdaterConfig(base: ?BundleUpdaterConfig, patch: ?BundleUpdaterPatch) ?BundleUpdaterConfig {
    if (patch) |value| {
        const current = base orelse BundleUpdaterConfig{};
        return .{
            .url = if (value.url) |url| url else current.url,
            .signature = if (value.signature) |signature| signature else current.signature,
            .checksum = if (value.checksum) |checksum| checksum else current.checksum,
        };
    }

    return base;
}

test "manifest parses main configuration into stable model" {
    const source =
        \\{
        \\  "productName": "MyApp",
        \\  "identifier": "com.example.myapp",
        \\  "version": "0.1.0",
        \\  "build": {
        \\    "frontendDist": "./dist",
        \\    "hostBinary": "zig-out/bin/my-app-host",
        \\    "devUrl": "http://localhost:5173",
        \\    "beforeDevCommand": "pnpm dev",
        \\    "beforeBuildCommand": "pnpm build"
        \\  },
        \\  "app": {
        \\    "windows": [
        \\      {
        \\        "label": "main",
        \\        "title": "MyApp",
        \\        "width": 1280,
        \\        "height": 800,
        \\        "resizable": true,
        \\        "visible": true
        \\      }
        \\    ],
        \\    "security": {
        \\      "csp": "default-src 'self'",
        \\      "headers": {
        \\        "Cross-Origin-Opener-Policy": "same-origin"
        \\      },
        \\      "capabilities": ["main-desktop"]
        \\    }
        \\  },
        \\  "plugins": {
        \\    "fs": {},
        \\    "sql": {
        \\      "connections": ["sqlite:app.db"]
        \\    }
        \\  },
        \\  "bundle": {
        \\    "active": true,
        \\    "targets": ["dir"],
        \\    "updater": {
        \\      "url": "https://downloads.example.com/MyApp.zip",
        \\      "signature": "manifest-signature",
        \\      "checksum": "manifest-checksum"
        \\    }
        \\  }
        \\}
    ;

    var parsed = try parseManifest(std.testing.allocator, source);
    defer parsed.deinit();

    try std.testing.expectEqualStrings("MyApp", parsed.value.productName);
    try std.testing.expectEqualStrings("com.example.myapp", parsed.value.identifier);
    try std.testing.expectEqualStrings("./dist", parsed.value.build.frontendDist);
    try std.testing.expectEqualStrings("zig-out/bin/my-app-host", parsed.value.build.hostBinary.?);
    try std.testing.expectEqual(@as(usize, 1), parsed.value.app.windows.len);
    try std.testing.expectEqualStrings("main", parsed.value.app.windows[0].label);
    try std.testing.expect(parsed.value.plugins != null);
    try std.testing.expect(parsed.value.bundle != null);
    try std.testing.expect(parsed.value.bundle.?.active);
    try std.testing.expect(parsed.value.bundle.?.updater != null);
    try std.testing.expectEqualStrings("https://downloads.example.com/MyApp.zip", parsed.value.bundle.?.updater.?.url.?);
    try std.testing.expectEqualStrings("manifest-signature", parsed.value.bundle.?.updater.?.signature.?);
    try std.testing.expectEqualStrings("manifest-checksum", parsed.value.bundle.?.updater.?.checksum.?);
}

test "manifest patch parses override fields" {
    const source =
        \\{
        \\  "build": {
        \\    "devUrl": "http://localhost:4173",
        \\    "hostBinary": "dist/host/app"
        \\  },
        \\  "app": {
        \\    "windows": [
        \\      {
        \\        "label": "main",
        \\        "title": "MyApp Windows",
        \\        "width": 1440,
        \\        "height": 900
        \\      }
        \\    ]
        \\  },
        \\  "bundle": {
        \\    "targets": ["dir", "msi"],
        \\    "updater": {
        \\      "signature": "patch-signature"
        \\    }
        \\  }
        \\}
    ;

    var parsed = try parseManifestPatch(std.testing.allocator, source);
    defer parsed.deinit();

    try std.testing.expect(parsed.value.build != null);
    try std.testing.expectEqualStrings("http://localhost:4173", parsed.value.build.?.devUrl.?);
    try std.testing.expectEqualStrings("dist/host/app", parsed.value.build.?.hostBinary.?);
    try std.testing.expect(parsed.value.app != null);
    try std.testing.expectEqual(@as(usize, 1), parsed.value.app.?.windows.?.len);
    try std.testing.expect(parsed.value.bundle != null);
    try std.testing.expectEqual(@as(usize, 2), parsed.value.bundle.?.targets.?.len);
    try std.testing.expect(parsed.value.bundle.?.updater != null);
    try std.testing.expectEqualStrings("patch-signature", parsed.value.bundle.?.updater.?.signature.?);
}

test "merge manifest applies platform override semantics" {
    const base = Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{
            .frontendDist = "./dist",
            .hostBinary = "zig-out/bin/my-app-host",
            .devUrl = "http://localhost:5173",
            .beforeDevCommand = "pnpm dev",
            .beforeBuildCommand = "pnpm build",
        },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp", .width = 1280, .height = 800 }},
            .security = .{
                .csp = "default-src 'self'",
                .capabilities = &.{"main-desktop"},
            },
        },
        .bundle = .{
            .active = true,
            .targets = &.{"dir"},
            .updater = .{
                .url = "https://downloads.example.com/base.zip",
                .signature = "base-signature",
                .checksum = "base-checksum",
            },
        },
    };

    const patch = ManifestPatch{
        .build = .{
            .devUrl = "http://localhost:4173",
            .hostBinary = "target/host/override-host",
        },
        .app = .{
            .windows = &.{.{ .label = "main", .title = "MyApp Windows", .width = 1440, .height = 900 }},
        },
        .bundle = .{
            .targets = &.{ "dir", "msi" },
            .updater = .{
                .signature = "patch-signature",
            },
        },
    };

    const merged = mergeManifest(base, patch);

    try std.testing.expectEqualStrings("MyApp", merged.productName);
    try std.testing.expectEqualStrings("http://localhost:4173", merged.build.devUrl.?);
    try std.testing.expectEqualStrings("target/host/override-host", merged.build.hostBinary.?);
    try std.testing.expectEqualStrings("MyApp Windows", merged.app.windows[0].title);
    try std.testing.expectEqual(@as(usize, 2), merged.bundle.?.targets.len);
    try std.testing.expect(merged.bundle.?.active);
    try std.testing.expect(merged.bundle.?.updater != null);
    try std.testing.expectEqualStrings("https://downloads.example.com/base.zip", merged.bundle.?.updater.?.url.?);
    try std.testing.expectEqualStrings("patch-signature", merged.bundle.?.updater.?.signature.?);
    try std.testing.expectEqualStrings("base-checksum", merged.bundle.?.updater.?.checksum.?);
}

test "resolve manifest records source platform" {
    const base = Manifest{
        .productName = "MyApp",
        .identifier = "com.example.myapp",
        .version = "0.1.0",
        .build = .{ .frontendDist = "./dist" },
        .app = .{ .windows = &.{.{ .label = "main", .title = "MyApp" }} },
    };

    const resolved = resolveManifestForPlatform(base, .{}, .windows);

    try std.testing.expect(resolved.platform.? == .windows);
    try std.testing.expectEqualStrings("MyApp", resolved.value.productName);
}
