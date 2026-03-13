const std = @import("std");

pub const ValidationMode = enum {
    request,
    config_write,
    config_load,
    security_check,
};

pub const ValueKind = enum {
    string,
    integer,
    boolean,
    float,
    enum_string,
    object,
    array,

    pub fn asText(self: ValueKind) []const u8 {
        return switch (self) {
            .string => "string",
            .integer => "integer",
            .boolean => "boolean",
            .float => "float",
            .enum_string => "enum_string",
            .object => "object",
            .array => "array",
        };
    }
};

pub const ValidationField = struct {
    key: []const u8,
    value: ValidationValue,
};

pub const ValidationValue = union(enum) {
    string: []const u8,
    integer: i64,
    boolean: bool,
    float: f64,
    object: []const ValidationField,
    array: usize,
    null: void,

    pub fn kind(self: ValidationValue) ValueKind {
        return switch (self) {
            .string => .string,
            .integer => .integer,
            .boolean => .boolean,
            .float => .float,
            .object => .object,
            .array => .array,
            .null => .object,
        };
    }
};

pub const LengthRange = struct {
    min: ?usize = null,
    max: ?usize = null,
};

pub const IntRange = struct {
    min: ?i64 = null,
    max: ?i64 = null,
};

pub const FloatRange = struct {
    min: ?f64 = null,
    max: ?f64 = null,
};

pub const ValidationRule = union(enum) {
    non_empty_string,
    string_length: LengthRange,
    int_range: IntRange,
    float_range: FloatRange,
    enum_string: []const []const u8,
    prefix: []const u8,
    suffix: []const u8,
    risk_confirmation: []const u8,
};

pub const RuleContext = struct {
    allocator: std.mem.Allocator,
    path: []const u8,
    mode: ValidationMode,
    confirm_risk: bool = false,
};

pub const FieldDefinition = struct {
    key: []const u8,
    required: bool = false,
    value_kind: ValueKind,
    rules: []const ValidationRule = &.{},
};

pub const ValidatorOptions = struct {
    mode: ValidationMode = .request,
    field_path_prefix: []const u8 = "",
    strict_unknown_fields: bool = true,
    confirm_risk: bool = false,
};

test "value kind text values stay stable" {
    try std.testing.expectEqualStrings("string", ValueKind.string.asText());
    try std.testing.expectEqualStrings("enum_string", ValueKind.enum_string.asText());
}
