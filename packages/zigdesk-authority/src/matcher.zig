const std = @import("std");
const model = @import("model.zig");

pub const Platform = model.Platform;
pub const Capability = model.Capability;
pub const AuthorityContext = model.AuthorityContext;
pub const CapabilityMatch = model.CapabilityMatch;

pub const MatchResult = struct {
    allocator: std.mem.Allocator,
    capability_ids: std.ArrayListUnmanaged([]const u8) = .empty,
    matches: std.ArrayListUnmanaged(CapabilityMatch) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.capability_ids.deinit(self.allocator);
        self.matches.deinit(self.allocator);
    }

    pub fn isEmpty(self: *const Self) bool {
        return self.matches.items.len == 0;
    }
};

pub const CapabilityMatcher = struct {
    pub fn match(
        allocator: std.mem.Allocator,
        capabilities: []const Capability,
        context: AuthorityContext,
    ) !MatchResult {
        var result = MatchResult.init(allocator);
        errdefer result.deinit();

        for (capabilities) |capability| {
            if (!matchesWindow(capability, context.window_label)) continue;
            if (!matchesPlatform(capability, context.platform)) continue;
            if (!matchesOrigin(capability, context.origin)) continue;

            try result.capability_ids.append(allocator, capability.identifier);
            try result.matches.append(allocator, .{
                .capability_identifier = capability.identifier,
                .permissions = capability.permissions,
            });
        }

        return result;
    }
};

fn matchesWindow(capability: Capability, window_label: []const u8) bool {
    for (capability.windows) |candidate| {
        if (std.mem.eql(u8, candidate, window_label)) return true;
    }
    return false;
}

fn matchesPlatform(capability: Capability, platform: Platform) bool {
    if (capability.platforms.len == 0) return true;
    for (capability.platforms) |candidate| {
        if (candidate == platform) return true;
    }
    return false;
}

fn matchesOrigin(capability: Capability, origin: []const u8) bool {
    if (capability.origins.len == 0) return true;
    for (capability.origins) |candidate| {
        if (std.mem.eql(u8, candidate, origin)) return true;
    }
    return false;
}

test "capability matcher matches by window platform and origin" {
    const capabilities = [_]Capability{
        .{
            .identifier = "main-desktop",
            .windows = &.{"main"},
            .platforms = &.{ .windows, .macos },
            .origins = &.{"app://local"},
            .permissions = &.{"fs.readWorkspace"},
        },
        .{
            .identifier = "settings-only",
            .windows = &.{"settings"},
            .platforms = &.{.windows},
            .origins = &.{"app://local"},
            .permissions = &.{"window.default"},
        },
    };

    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .command_descriptor = .{ .name = "fs.readTextFile" },
    };

    var result = try CapabilityMatcher.match(std.testing.allocator, capabilities[0..], context);
    defer result.deinit();

    try std.testing.expectEqual(@as(usize, 1), result.matches.items.len);
    try std.testing.expectEqualStrings("main-desktop", result.matches.items[0].capability_identifier);
}

test "capability matcher rejects origin and platform mismatches" {
    const capabilities = [_]Capability{
        .{
            .identifier = "main-desktop",
            .windows = &.{"main"},
            .platforms = &.{.macos},
            .origins = &.{"app://local"},
            .permissions = &.{"fs.readWorkspace"},
        },
        .{
            .identifier = "main-remote",
            .windows = &.{"main"},
            .platforms = &.{.windows},
            .origins = &.{"https://app.example.com"},
            .permissions = &.{"http.default"},
        },
    };

    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .command_descriptor = .{ .name = "fs.readTextFile" },
    };

    var result = try CapabilityMatcher.match(std.testing.allocator, capabilities[0..], context);
    defer result.deinit();

    try std.testing.expect(result.isEmpty());
}

test "capability matcher differentiates windows" {
    const capabilities = [_]Capability{
        .{
            .identifier = "main-desktop",
            .windows = &.{"main"},
            .permissions = &.{"app.default"},
        },
        .{
            .identifier = "settings-desktop",
            .windows = &.{"settings"},
            .permissions = &.{"window.default"},
        },
    };

    const main_context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "window.show",
        .command_descriptor = .{ .name = "window.show" },
    };

    const settings_context = AuthorityContext{
        .platform = .windows,
        .window_label = "settings",
        .webview_label = "settings",
        .origin = "app://local",
        .command_name = "window.show",
        .command_descriptor = .{ .name = "window.show" },
    };

    var main_result = try CapabilityMatcher.match(std.testing.allocator, capabilities[0..], main_context);
    defer main_result.deinit();

    var settings_result = try CapabilityMatcher.match(std.testing.allocator, capabilities[0..], settings_context);
    defer settings_result.deinit();

    try std.testing.expectEqualStrings("main-desktop", main_result.matches.items[0].capability_identifier);
    try std.testing.expectEqualStrings("settings-desktop", settings_result.matches.items[0].capability_identifier);
}
