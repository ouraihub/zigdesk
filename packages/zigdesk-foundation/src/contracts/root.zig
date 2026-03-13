const std = @import("std");

pub const MODULE_NAME = "contracts";

pub const ModuleStage = enum {
    scaffold,
};

pub const MODULE_STAGE: ModuleStage = .scaffold;

pub const envelope = @import("envelope.zig");
pub const task = @import("task.zig");

test {
    std.testing.refAllDecls(@This());
}

test "contracts module scaffold is available" {
    try std.testing.expectEqualStrings("contracts", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .scaffold);
}
