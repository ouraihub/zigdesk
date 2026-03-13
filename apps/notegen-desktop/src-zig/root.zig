const std = @import("std");

pub const MODULE_NAME = "notegen-desktop-host";

pub const host = @import("host.zig");
pub const commands = @import("commands/root.zig");
pub const workspace = @import("workspace/root.zig");
pub const notes = @import("notes/root.zig");
pub const settings = @import("settings/root.zig");
pub const search = @import("search/root.zig");

pub fn run(allocator: std.mem.Allocator) !void {
    try host.run(allocator);
}

test {
    std.testing.refAllDecls(@This());
}
