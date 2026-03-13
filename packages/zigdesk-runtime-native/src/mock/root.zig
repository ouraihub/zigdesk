const std = @import("std");

pub const MODULE_NAME = "mock";

pub const runtime = @import("runtime.zig");

pub const MockRuntime = runtime.MockRuntime;
pub const MockWindow = runtime.MockWindow;
pub const MockLogEntry = runtime.MockLogEntry;
pub const MockLogKind = runtime.MockLogKind;

test {
    std.testing.refAllDecls(@This());
}

test "mock runtime exports are available" {
    try std.testing.expectEqualStrings("mock", MODULE_NAME);
}
