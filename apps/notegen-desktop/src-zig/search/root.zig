const commands = @import("../commands/root.zig");

pub const MODULE_NAME = "search";

pub const CommandNames = struct {
    pub const query = "search.query";
    pub const rebuild = "search.rebuild";
};

const command_specs = [_]commands.CommandSpec{
    .{ .name = CommandNames.query, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.rebuild, .owner_module = MODULE_NAME },
};

pub const Module = struct {
    pub fn init() Module {
        return .{};
    }

    pub fn deinit(self: *Module) void {
        _ = self;
    }

    pub fn commandSource(self: *const Module) commands.CommandSource {
        _ = self;
        return .{ .module_name = MODULE_NAME, .command_specs = &command_specs };
    }
};

test "search module exposes command source" {
    const module = Module.init();
    const source = module.commandSource();
    try @import("std").testing.expectEqualStrings(MODULE_NAME, source.module_name);
    try @import("std").testing.expectEqual(@as(usize, 2), source.command_specs.len);
}
