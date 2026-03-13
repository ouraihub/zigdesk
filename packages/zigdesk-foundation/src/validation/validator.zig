const std = @import("std");
const issue_model = @import("issue.zig");
const report_model = @import("report.zig");
const rule_model = @import("rule.zig");
const rules_basic = @import("rules_basic.zig");

pub const ValidationIssue = issue_model.ValidationIssue;
pub const ValidationSeverity = issue_model.ValidationSeverity;
pub const ValidationReport = report_model.ValidationReport;
pub const ValidationMode = rule_model.ValidationMode;
pub const ValueKind = rule_model.ValueKind;
pub const ValidationField = rule_model.ValidationField;
pub const ValidationValue = rule_model.ValidationValue;
pub const ValidationRule = rule_model.ValidationRule;
pub const RuleContext = rule_model.RuleContext;
pub const FieldDefinition = rule_model.FieldDefinition;
pub const ValidatorOptions = rule_model.ValidatorOptions;

pub const Validator = struct {
    allocator: std.mem.Allocator,
    fields: []const FieldDefinition,
    options: ValidatorOptions,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator, fields: []const FieldDefinition, options: ValidatorOptions) Self {
        return .{
            .allocator = allocator,
            .fields = fields,
            .options = options,
        };
    }

    pub fn validateObject(self: *const Self, input: []const ValidationField) !ValidationReport {
        var report = ValidationReport.init(self.allocator);
        errdefer report.deinit();

        if (self.options.strict_unknown_fields) {
            for (input) |field| {
                if (findDefinition(self.fields, field.key) == null) {
                    const path = try buildFieldPath(self.allocator, self.options.field_path_prefix, field.key);
                    defer self.allocator.free(path);

                    try report.addIssue(
                        ValidationIssue.init(path, "UNKNOWN_FIELD", "field is not allowed", .@"error")
                            .withHint("remove the unknown field or declare it in the schema")
                            .withRetryable(true),
                    );
                }
            }
        }

        for (self.fields) |definition| {
            const maybe_field = findInputField(input, definition.key);
            const path = try buildFieldPath(self.allocator, self.options.field_path_prefix, definition.key);
            defer self.allocator.free(path);

            if (maybe_field == null) {
                if (definition.required) {
                    try report.addIssue(
                        ValidationIssue.init(path, "REQUIRED_FIELD_MISSING", "required field is missing", .@"error")
                            .withHint("provide the missing field before retrying")
                            .withRetryable(true),
                    );
                }
                continue;
            }

            const field = maybe_field.?;
            if (!matchesKind(definition.value_kind, field.value)) {
                const hint = try typeHint(self.allocator, definition.value_kind);
                defer self.allocator.free(hint);

                try report.addIssue(
                    ValidationIssue.init(path, "TYPE_MISMATCH", "field type does not match the schema", .@"error")
                        .withHint(hint)
                        .withRetryable(true),
                );
                continue;
            }

            try rules_basic.applyRules(&report, .{
                .allocator = self.allocator,
                .path = path,
                .mode = self.options.mode,
                .confirm_risk = self.options.confirm_risk,
            }, field.value, definition.rules);
        }

        return report;
    }
};

fn findDefinition(fields: []const FieldDefinition, key: []const u8) ?FieldDefinition {
    for (fields) |field| {
        if (std.mem.eql(u8, field.key, key)) {
            return field;
        }
    }
    return null;
}

fn findInputField(input: []const ValidationField, key: []const u8) ?ValidationField {
    for (input) |field| {
        if (std.mem.eql(u8, field.key, key)) {
            return field;
        }
    }
    return null;
}

fn matchesKind(expected: ValueKind, value: ValidationValue) bool {
    return switch (expected) {
        .enum_string => value == .string,
        .string => value == .string,
        .integer => value == .integer,
        .boolean => value == .boolean,
        .float => value == .float,
        .object => value == .object,
        .array => value == .array,
    };
}

fn buildFieldPath(allocator: std.mem.Allocator, prefix: []const u8, key: []const u8) ![]u8 {
    if (prefix.len == 0) {
        return allocator.dupe(u8, key);
    }
    return std.fmt.allocPrint(allocator, "{s}.{s}", .{ prefix, key });
}

fn typeHint(allocator: std.mem.Allocator, kind: ValueKind) ![]u8 {
    return std.fmt.allocPrint(allocator, "expected {s}", .{kind.asText()});
}

test "validator rejects unknown fields and missing required fields" {
    const definitions = [_]FieldDefinition{
        .{ .key = "provider", .required = true, .value_kind = .enum_string },
        .{ .key = "timeout_ms", .required = false, .value_kind = .integer },
    };
    const input = [_]ValidationField{
        .{ .key = "unknown", .value = .{ .string = "value" } },
    };

    const validator = Validator.init(std.testing.allocator, definitions[0..], .{
        .mode = .request,
        .field_path_prefix = "params",
        .strict_unknown_fields = true,
    });

    var report = try validator.validateObject(input[0..]);
    defer report.deinit();

    try std.testing.expectEqual(@as(usize, 2), report.issueCount());
    try std.testing.expectEqualStrings("params.unknown", report.issues.items[0].path);
    try std.testing.expectEqualStrings("params.provider", report.issues.items[1].path);
}

test "validator checks type and basic rules" {
    const definitions = [_]FieldDefinition{
        .{
            .key = "port",
            .required = true,
            .value_kind = .integer,
            .rules = &.{.{ .int_range = .{ .min = 1, .max = 65535 } }},
        },
        .{
            .key = "host",
            .required = true,
            .value_kind = .string,
            .rules = &.{.non_empty_string},
        },
    };
    const input = [_]ValidationField{
        .{ .key = "port", .value = .{ .integer = 0 } },
        .{ .key = "host", .value = .{ .boolean = true } },
    };

    const validator = Validator.init(std.testing.allocator, definitions[0..], .{
        .mode = .config_write,
        .field_path_prefix = "gateway",
    });

    var report = try validator.validateObject(input[0..]);
    defer report.deinit();

    try std.testing.expectEqual(@as(usize, 2), report.issueCount());
    try std.testing.expectEqualStrings("VALUE_OUT_OF_RANGE", report.issues.items[0].code);
    try std.testing.expectEqualStrings("TYPE_MISMATCH", report.issues.items[1].code);
}

test "validator supports risk confirmation flows" {
    const definitions = [_]FieldDefinition{
        .{
            .key = "host",
            .required = true,
            .value_kind = .string,
            .rules = &.{.{ .risk_confirmation = "binding to public interface requires confirmation" }},
        },
    };
    const input = [_]ValidationField{
        .{ .key = "host", .value = .{ .string = "0.0.0.0" } },
    };

    const validator_without_confirm = Validator.init(std.testing.allocator, definitions[0..], .{
        .mode = .config_write,
        .field_path_prefix = "gateway",
        .confirm_risk = false,
    });
    var report_without_confirm = try validator_without_confirm.validateObject(input[0..]);
    defer report_without_confirm.deinit();

    try std.testing.expect(report_without_confirm.requiresRiskConfirmation());

    const validator_with_confirm = Validator.init(std.testing.allocator, definitions[0..], .{
        .mode = .config_write,
        .field_path_prefix = "gateway",
        .confirm_risk = true,
    });
    var report_with_confirm = try validator_with_confirm.validateObject(input[0..]);
    defer report_with_confirm.deinit();

    try std.testing.expect(report_with_confirm.isOk());
}
