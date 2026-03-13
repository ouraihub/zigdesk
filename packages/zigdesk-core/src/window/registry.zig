const std = @import("std");
const runtime = @import("zigdesk-runtime");

pub const RuntimeWindow = runtime.RuntimeWindow;

pub const WindowState = enum {
    creating,
    ready,
    closing,
    closed,
};

pub const WindowModel = struct {
    label: []const u8,
    title: []const u8,
    is_main: bool = false,
    webview_label: []const u8,
    capability_ids: []const []const u8 = &.{},
    created_at_unix_ms: i64 = 0,
    state: WindowState = .creating,
    runtime_window: ?RuntimeWindow = null,
};

pub const WindowRegistry = struct {
    allocator: std.mem.Allocator,
    windows: std.ArrayListUnmanaged(WindowModel) = .empty,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        for (self.windows.items) |*window| {
            freeWindowModel(self.allocator, window);
        }
        self.windows.deinit(self.allocator);
    }

    pub fn registerWindow(self: *Self, model: WindowModel) !void {
        if (self.getWindow(model.label) != null) {
            return error.DuplicateWindowLabel;
        }

        try self.windows.append(self.allocator, try cloneWindowModel(self.allocator, model));
    }

    pub fn getWindow(self: *Self, label: []const u8) ?*WindowModel {
        for (self.windows.items) |*window| {
            if (std.mem.eql(u8, window.label, label)) return window;
        }
        return null;
    }

    pub fn getWindowConst(self: *const Self, label: []const u8) ?*const WindowModel {
        for (self.windows.items) |*window| {
            if (std.mem.eql(u8, window.label, label)) return window;
        }
        return null;
    }

    pub fn listWindows(self: *const Self) []const WindowModel {
        return self.windows.items;
    }

    pub fn removeWindow(self: *Self, label: []const u8) bool {
        for (self.windows.items, 0..) |*window, index| {
            if (std.mem.eql(u8, window.label, label)) {
                var removed = self.windows.orderedRemove(index);
                freeWindowModel(self.allocator, &removed);
                return true;
            }
        }
        return false;
    }

    pub fn getMainWindow(self: *Self) ?*WindowModel {
        for (self.windows.items) |*window| {
            if (window.is_main) return window;
        }
        return null;
    }

    pub fn handleRuntimeClosed(self: *Self, label: []const u8) bool {
        return self.removeWindow(label);
    }
};

fn cloneWindowModel(allocator: std.mem.Allocator, model: WindowModel) !WindowModel {
    const capability_ids = try allocator.alloc([]const u8, model.capability_ids.len);
    errdefer allocator.free(capability_ids);

    for (model.capability_ids, 0..) |capability_id, index| {
        capability_ids[index] = try allocator.dupe(u8, capability_id);
    }

    const now_ms: i64 = @intCast(std.time.milliTimestamp());

    return .{
        .label = try allocator.dupe(u8, model.label),
        .title = try allocator.dupe(u8, model.title),
        .is_main = model.is_main,
        .webview_label = try allocator.dupe(u8, model.webview_label),
        .capability_ids = capability_ids,
        .created_at_unix_ms = if (model.created_at_unix_ms == 0) now_ms else model.created_at_unix_ms,
        .state = model.state,
        .runtime_window = model.runtime_window,
    };
}

fn freeWindowModel(allocator: std.mem.Allocator, model: *WindowModel) void {
    allocator.free(model.label);
    allocator.free(model.title);
    allocator.free(model.webview_label);
    for (model.capability_ids) |capability_id| {
        allocator.free(capability_id);
    }
    allocator.free(model.capability_ids);
    model.* = undefined;
}

test "window registry registers and returns window model" {
    var registry = WindowRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.registerWindow(.{
        .label = "main",
        .title = "Main",
        .is_main = true,
        .webview_label = "main",
        .capability_ids = &.{"main-desktop"},
        .state = .ready,
    });

    const window = registry.getWindow("main").?;
    try std.testing.expect(window.is_main);
    try std.testing.expect(window.state == .ready);
    try std.testing.expectEqualStrings("main-desktop", window.capability_ids[0]);
    try std.testing.expect(window.created_at_unix_ms > 0);
}

test "window registry rejects duplicate labels" {
    var registry = WindowRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.registerWindow(.{ .label = "main", .title = "Main", .webview_label = "main" });
    try std.testing.expectError(error.DuplicateWindowLabel, registry.registerWindow(
        .{ .label = "main", .title = "Duplicate", .webview_label = "main" },
    ));
}

test "window registry lists windows and returns main window" {
    var registry = WindowRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.registerWindow(.{ .label = "main", .title = "Main", .webview_label = "main", .is_main = true });
    try registry.registerWindow(.{ .label = "settings", .title = "Settings", .webview_label = "settings" });

    try std.testing.expectEqual(@as(usize, 2), registry.listWindows().len);
    try std.testing.expectEqualStrings("main", registry.getMainWindow().?.label);
}

test "window registry removes closed windows" {
    var registry = WindowRegistry.init(std.testing.allocator);
    defer registry.deinit();

    try registry.registerWindow(.{ .label = "main", .title = "Main", .webview_label = "main" });
    try std.testing.expect(registry.handleRuntimeClosed("main"));
    try std.testing.expect(registry.getWindow("main") == null);
    try std.testing.expect(!registry.handleRuntimeClosed("missing"));
}
