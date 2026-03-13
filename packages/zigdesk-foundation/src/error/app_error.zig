const std = @import("std");

pub const AppError = struct {
    code: []const u8,
    message: []const u8,
    user_message: ?[]const u8 = null,
    retryable: bool = false,
    target: ?[]const u8 = null,
    details_json: ?[]const u8 = null,

    const Self = @This();

    pub fn init(error_code: []const u8, message: []const u8) Self {
        return .{
            .code = error_code,
            .message = message,
        };
    }

    pub fn withUserMessage(self: Self, user_message: []const u8) Self {
        var next = self;
        next.user_message = user_message;
        return next;
    }

    pub fn withRetryable(self: Self, retryable: bool) Self {
        var next = self;
        next.retryable = retryable;
        return next;
    }

    pub fn withTarget(self: Self, target: []const u8) Self {
        var next = self;
        next.target = target;
        return next;
    }

    pub fn withDetailsJson(self: Self, details_json: []const u8) Self {
        var next = self;
        next.details_json = details_json;
        return next;
    }
};

test "app error builder keeps optional fields" {
    const app_error = AppError.init("CONFIG_WRITE_FAILED", "failed to persist config")
        .withUserMessage("配置写入失败")
        .withRetryable(true)
        .withTarget("logging.level")
        .withDetailsJson("{\"path\":\"logging.level\"}");

    try std.testing.expectEqualStrings("CONFIG_WRITE_FAILED", app_error.code);
    try std.testing.expectEqualStrings("failed to persist config", app_error.message);
    try std.testing.expect(app_error.user_message != null);
    try std.testing.expectEqualStrings("配置写入失败", app_error.user_message.?);
    try std.testing.expect(app_error.retryable);
    try std.testing.expect(app_error.target != null);
    try std.testing.expectEqualStrings("logging.level", app_error.target.?);
    try std.testing.expect(app_error.details_json != null);
}
