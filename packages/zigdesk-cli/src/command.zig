const std = @import("std");

pub const CommandKind = enum {
    help,
    info,
    doctor,
    init,
    dev,
    build,
    bundle,
    plugin_new,

    pub fn asText(self: CommandKind) []const u8 {
        return switch (self) {
            .help => "help",
            .info => "info",
            .doctor => "doctor",
            .init => "init",
            .dev => "dev",
            .build => "build",
            .bundle => "bundle",
            .plugin_new => "plugin new",
        };
    }
};

pub const CliCommand = struct {
    kind: CommandKind,
    args: []const []const u8,
};

pub fn parseCommand(args: []const []const u8) CliCommand {
    if (args.len == 0) return .{ .kind = .help, .args = &.{} };

    if (std.mem.eql(u8, args[0], "info")) return .{ .kind = .info, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "doctor")) return .{ .kind = .doctor, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "init")) return .{ .kind = .init, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "dev")) return .{ .kind = .dev, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "build")) return .{ .kind = .build, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "bundle")) return .{ .kind = .bundle, .args = args[1..] };
    if (std.mem.eql(u8, args[0], "plugin") and args.len >= 2 and std.mem.eql(u8, args[1], "new")) {
        return .{ .kind = .plugin_new, .args = args[2..] };
    }

    return .{ .kind = .help, .args = args };
}

test "command parser recognizes supported commands" {
    try std.testing.expect(parseCommand(&.{"info"}).kind == .info);
    try std.testing.expect(parseCommand(&.{"doctor"}).kind == .doctor);
    try std.testing.expect(parseCommand(&.{ "plugin", "new", "fs" }).kind == .plugin_new);
    try std.testing.expect(parseCommand(&.{"unknown"}).kind == .help);
}
