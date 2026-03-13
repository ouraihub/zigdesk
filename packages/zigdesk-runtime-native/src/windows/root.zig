const std = @import("std");

pub const MODULE_NAME = "windows";

pub const runtime = @import("runtime.zig");

pub const WindowsRuntime = runtime.WindowsRuntime;
pub const WindowsWindow = runtime.WindowsWindow;

test {
    std.testing.refAllDecls(@This());
}

test "windows runtime module exports skeleton runtime" {
    try std.testing.expectEqualStrings("windows", MODULE_NAME);
}
