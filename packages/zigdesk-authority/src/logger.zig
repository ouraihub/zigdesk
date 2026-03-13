const std = @import("std");
const foundation = @import("zigdesk-foundation");
const model = @import("model.zig");

pub const Logger = foundation.Logger;
pub const LogField = foundation.LogField;
pub const AuthorityContext = model.AuthorityContext;
pub const AuthorityDecision = model.AuthorityDecision;

pub const AuthorityLogger = struct {
    logger: *Logger,

    const Self = @This();

    pub fn init(logger: *Logger) Self {
        return .{ .logger = logger };
    }

    pub fn recordDecision(self: *Self, allocator: std.mem.Allocator, context: AuthorityContext, decision: AuthorityDecision) !void {
        const matched_capabilities = try joinStrings(allocator, decision.matched_capabilities);
        defer allocator.free(matched_capabilities);

        const matched_permissions = try joinStrings(allocator, decision.matched_permissions);
        defer allocator.free(matched_permissions);

        const reason = decision.reason orelse "";
        const decision_text = if (decision.allow) "allow" else "deny";

        const fields = [_]LogField{
            LogField.string("command", context.command_name),
            LogField.string("window", context.window_label),
            LogField.string("webview", context.webview_label),
            LogField.string("origin", context.origin),
            LogField.string("decision", decision_text),
            LogField.string("reason", reason),
            LogField.string("matched_capabilities", matched_capabilities),
            LogField.string("matched_permissions", matched_permissions),
        };

        var subsystem = self.logger.child("authority").child("decision");
        if (decision.allow) {
            subsystem.info("authority decision", fields[0..]);
        } else {
            subsystem.warn("authority decision", fields[0..]);
        }
    }
};

fn joinStrings(allocator: std.mem.Allocator, items: []const []const u8) ![]u8 {
    if (items.len == 0) {
        return allocator.dupe(u8, "");
    }

    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);

    for (items, 0..) |item, index| {
        if (index > 0) {
            try writer.writeAll(",");
        }
        try writer.writeAll(item);
    }

    return buffer.toOwnedSlice(allocator);
}

test "authority logger records decision fields into memory sink" {
    var memory_sink = foundation.MemorySink.init(std.testing.allocator, 8);
    defer memory_sink.deinit();

    var logger = foundation.Logger.init(memory_sink.asLogSink(), .info);
    defer logger.deinit();

    var authority_logger = AuthorityLogger.init(&logger);
    const context = AuthorityContext{
        .platform = .windows,
        .window_label = "main",
        .webview_label = "main",
        .origin = "app://local",
        .command_name = "fs.readTextFile",
        .command_descriptor = .{ .name = "fs.readTextFile" },
    };
    var decision = AuthorityDecision.allowDecision(&.{"main-desktop"}, &.{"fs.readWorkspace"});
    defer decision.deinit();

    try authority_logger.recordDecision(std.testing.allocator, context, decision);

    const latest = memory_sink.latest().?;
    try std.testing.expectEqualStrings("authority/decision", latest.subsystem);
    try std.testing.expectEqualStrings("authority decision", latest.message);
    try std.testing.expect(latest.level == .info);
    try std.testing.expectEqualStrings("fs.readTextFile", latest.fields[0].value.string);
    try std.testing.expectEqualStrings("main-desktop", latest.fields[6].value.string);
}
