const std = @import("std");
const issue_model = @import("issue.zig");
const report_model = @import("report.zig");
const rule_model = @import("rule.zig");

pub const ValidationIssue = issue_model.ValidationIssue;
pub const ValidationSeverity = issue_model.ValidationSeverity;
pub const ValidationReport = report_model.ValidationReport;
pub const RuleContext = rule_model.RuleContext;
pub const ValidationRule = rule_model.ValidationRule;
pub const ValidationValue = rule_model.ValidationValue;

pub fn applyRules(report: *ValidationReport, context: RuleContext, value: ValidationValue, rules: []const ValidationRule) !void {
    for (rules) |rule| {
        switch (rule) {
            .non_empty_string => {
                if (value == .string) {
                    if (std.mem.trim(u8, value.string, " \t\r\n").len == 0) {
                        try report.addIssue(
                            ValidationIssue.init(context.path, "EMPTY_STRING", "value must not be empty", .@"error")
                                .withHint("provide a non-empty string")
                                .withRetryable(true),
                        );
                    }
                }
            },
            .string_length => |range| {
                if (value == .string) {
                    const len = value.string.len;
                    if (range.min) |min| {
                        if (len < min) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_TOO_SHORT", "string is shorter than allowed", .@"error")
                                    .withHint("increase the string length")
                                    .withRetryable(true),
                            );
                        }
                    }
                    if (range.max) |max| {
                        if (len > max) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_TOO_LONG", "string is longer than allowed", .@"error")
                                    .withHint("shorten the string value")
                                    .withRetryable(true),
                            );
                        }
                    }
                }
            },
            .int_range => |range| {
                if (value == .integer) {
                    if (range.min) |min| {
                        if (value.integer < min) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_OUT_OF_RANGE", "integer is below the allowed minimum", .@"error")
                                    .withHint("use a value inside the allowed range")
                                    .withRetryable(true),
                            );
                        }
                    }
                    if (range.max) |max| {
                        if (value.integer > max) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_OUT_OF_RANGE", "integer exceeds the allowed maximum", .@"error")
                                    .withHint("use a value inside the allowed range")
                                    .withRetryable(true),
                            );
                        }
                    }
                }
            },
            .float_range => |range| {
                if (value == .float) {
                    if (range.min) |min| {
                        if (value.float < min) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_OUT_OF_RANGE", "float is below the allowed minimum", .@"error")
                                    .withHint("use a value inside the allowed range")
                                    .withRetryable(true),
                            );
                        }
                    }
                    if (range.max) |max| {
                        if (value.float > max) {
                            try report.addIssue(
                                ValidationIssue.init(context.path, "VALUE_OUT_OF_RANGE", "float exceeds the allowed maximum", .@"error")
                                    .withHint("use a value inside the allowed range")
                                    .withRetryable(true),
                            );
                        }
                    }
                }
            },
            .enum_string => |allowed| {
                if (value == .string) {
                    var matched = false;
                    for (allowed) |candidate| {
                        if (std.mem.eql(u8, value.string, candidate)) {
                            matched = true;
                            break;
                        }
                    }
                    if (!matched) {
                        try report.addIssue(
                            ValidationIssue.init(context.path, "ENUM_VALUE_INVALID", "value is not in the allowed enum set", .@"error")
                                .withHint("use one of the declared enum values")
                                .withRetryable(true),
                        );
                    }
                }
            },
            .prefix => |expected| {
                if (value == .string and !std.mem.startsWith(u8, value.string, expected)) {
                    try report.addIssue(
                        ValidationIssue.init(context.path, "PREFIX_MISMATCH", "string does not have the required prefix", .@"error")
                            .withRetryable(true),
                    );
                }
            },
            .suffix => |expected| {
                if (value == .string and !std.mem.endsWith(u8, value.string, expected)) {
                    try report.addIssue(
                        ValidationIssue.init(context.path, "SUFFIX_MISMATCH", "string does not have the required suffix", .@"error")
                            .withRetryable(true),
                    );
                }
            },
            .risk_confirmation => |message| {
                if (!context.confirm_risk) {
                    try report.addIssue(
                        ValidationIssue.init(context.path, "RISK_CONFIRMATION_REQUIRED", message, .@"error")
                            .withHint("retry with explicit risk confirmation")
                            .withRetryable(true),
                    );
                }
            },
        }
    }
}

test "basic rules catch empty strings and enum mismatch" {
    var report = ValidationReport.init(std.testing.allocator);
    defer report.deinit();

    try applyRules(&report, .{
        .allocator = std.testing.allocator,
        .path = "params.provider",
        .mode = .request,
    }, .{ .string = "   " }, &.{
        .non_empty_string,
        .{ .enum_string = &.{ "openai", "anthropic" } },
    });

    try std.testing.expectEqual(@as(usize, 2), report.issueCount());
}

test "basic rules catch integer range and risk confirmation" {
    var report = ValidationReport.init(std.testing.allocator);
    defer report.deinit();

    try applyRules(&report, .{
        .allocator = std.testing.allocator,
        .path = "gateway.port",
        .mode = .config_write,
        .confirm_risk = false,
    }, .{ .integer = 0 }, &.{
        .{ .int_range = .{ .min = 1, .max = 65535 } },
        .{ .risk_confirmation = "binding to public interface requires confirmation" },
    });

    try std.testing.expectEqual(@as(usize, 2), report.issueCount());
    try std.testing.expect(report.requiresRiskConfirmation());
}
