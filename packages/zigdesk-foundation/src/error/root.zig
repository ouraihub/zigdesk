const std = @import("std");

pub const MODULE_NAME = "error";

pub const ModuleStage = enum {
    scaffold,
};

pub const MODULE_STAGE: ModuleStage = .scaffold;

pub const codes = @import("codes.zig");
pub const app_error = @import("app_error.zig");
pub const mapping = @import("mapping.zig");

pub const AppError = app_error.AppError;
pub const MappingContext = mapping.MappingContext;
pub const Domain = mapping.Domain;
pub const InternalErrorKind = mapping.InternalErrorKind;

test {
    std.testing.refAllDecls(@This());
}

test "error module scaffold is available" {
    try std.testing.expectEqualStrings("error", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .scaffold);
}
