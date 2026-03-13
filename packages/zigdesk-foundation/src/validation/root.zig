const std = @import("std");

pub const MODULE_NAME = "validation";

pub const ModuleStage = enum {
    scaffold,
};

pub const MODULE_STAGE: ModuleStage = .scaffold;

pub const issue = @import("issue.zig");
pub const report = @import("report.zig");
pub const rule = @import("rule.zig");
pub const rules_basic = @import("rules_basic.zig");
pub const validator = @import("validator.zig");
pub const adapters = struct {
    pub const manifest = @import("adapters/manifest.zig");
    pub const capability = @import("adapters/capability.zig");
    pub const permission = @import("adapters/permission.zig");
    pub const scope = @import("adapters/scope.zig");
};

pub const ValidationIssue = issue.ValidationIssue;
pub const ValidationSeverity = issue.ValidationSeverity;
pub const ValidationReport = report.ValidationReport;
pub const ValidationMode = rule.ValidationMode;
pub const ValueKind = rule.ValueKind;
pub const ValidationField = rule.ValidationField;
pub const ValidationValue = rule.ValidationValue;
pub const ValidationRule = rule.ValidationRule;
pub const RuleContext = rule.RuleContext;
pub const FieldDefinition = rule.FieldDefinition;
pub const ValidatorOptions = rule.ValidatorOptions;
pub const Validator = validator.Validator;

test {
    std.testing.refAllDecls(@This());
}

test "validation module scaffold is available" {
    try std.testing.expectEqualStrings("validation", MODULE_NAME);
    try std.testing.expectEqualStrings("error", ValidationSeverity.@"error".asText());
    try std.testing.expectEqualStrings("request", @tagName(ValidationMode.request));
}
