const std = @import("std");
const command = @import("command.zig");
const init_cmd = @import("init.zig");
const build_cmd = @import("build_cmd.zig");
const dev_cmd = @import("dev.zig");
const bundle_cmd = @import("bundle_cmd.zig");
const plugin_new_cmd = @import("plugin_new.zig");
const info = @import("info.zig");
const doctor = @import("doctor.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();
    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    var output: std.ArrayListUnmanaged(u8) = .empty;
    defer output.deinit(allocator);
    const output_writer = output.writer(allocator);

    runCli(allocator, if (args.len > 1) args[1..] else &.{}, output_writer) catch |err| {
        var stderr_buffer: [4096]u8 = undefined;
        var stderr_writer = std.fs.File.stderr().writer(&stderr_buffer);
        try stderr_writer.interface.print("[error] {s}\n", .{@errorName(err)});
        try stderr_writer.interface.writeAll("Run `zigdesk` to view available commands.\n");
        try stderr_writer.interface.flush();
        std.process.exit(1);
    };

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buffer);
    try stdout_writer.interface.writeAll(output.items);
    try stdout_writer.interface.flush();
}

pub fn runCli(allocator: std.mem.Allocator, args: []const []const u8, writer: anytype) !void {
    var out = writer;
    const parsed = command.parseCommand(args);
    switch (parsed.kind) {
        .help => try writeHelp(out),
        .info => {
            const cwd = try std.fs.cwd().realpathAlloc(allocator, ".");
            defer allocator.free(cwd);
            try out.writeAll("[info] inspecting project\n");
            var summary = try info.inspectProject(allocator, cwd);
            defer summary.deinit();
            try out.print(
                "product={s}\nidentifier={s}\nversion={s}\nplatform={s}\nwindows={d}\ncapabilities={d}\npermissions={d}\nfrontendDist={s}\ndevUrl={s}\n",
                .{ summary.product_name, summary.identifier, summary.version, summary.platform, summary.window_count, summary.capability_count, summary.permission_count, summary.frontend_dist, summary.dev_url orelse "<none>" },
            );
        },
        .doctor => {
            const cwd = try std.fs.cwd().realpathAlloc(allocator, ".");
            defer allocator.free(cwd);
            try out.writeAll("[doctor] running checks\n");
            var report = try doctor.runDoctor(allocator, cwd);
            defer report.deinit();
            for (report.checks.items) |check| {
                try out.print("[{s}] {s}: {s}\n", .{ @tagName(check.status), check.name, check.message });
            }
        },
        .init => {
            const project_dir = if (parsed.args.len > 0) parsed.args[0] else ".";
            const template = if (parsed.args.len > 1) init_cmd.TemplateKind.fromText(parsed.args[1]) else init_cmd.TemplateKind.vanilla_ts;
            try init_cmd.runInit(allocator, project_dir, template, out);
        },
        .build => {
            const project_dir = if (parsed.args.len > 0) parsed.args[0] else ".";
            var report = try build_cmd.runBuild(allocator, project_dir, out);
            defer report.deinit();
        },
        .dev => {
            const project_dir = if (parsed.args.len > 0) parsed.args[0] else ".";
            var report = try dev_cmd.runDev(allocator, project_dir, out);
            defer report.deinit();
        },
        .bundle => {
            const project_dir = if (parsed.args.len > 0) parsed.args[0] else ".";
            var report = try bundle_cmd.runBundle(allocator, project_dir, out);
            defer report.deinit();
        },
        .plugin_new => {
            const plugin_name = if (parsed.args.len > 0) parsed.args[0] else "example";
            const project_dir = if (parsed.args.len > 1) parsed.args[1] else ".";
            var report = try plugin_new_cmd.runPluginNew(allocator, project_dir, plugin_name, out);
            defer report.deinit();
        },
    }
}

fn writeHelp(writer: anytype) !void {
    var out = writer;
    try out.writeAll(
        "zigdesk commands\n" ++
            "\n" ++
            "  info                     Show project summary\n" ++
            "  doctor                   Check workspace dependencies\n" ++
            "  init [dir] [template]    Create a new zigdesk project\n" ++
            "  dev [dir]                Run minimal dev workflow\n" ++
            "  build [dir]              Produce build artifacts\n" ++
            "  bundle [dir]             Produce dir bundle artifacts\n" ++
            "  plugin new [name] [dir]  Create a plugin skeleton\n" ++
            "\n" ++
            "Templates: vanilla-ts, svelte-ts\n",
    );
}

test "runCli help prints command overview" {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    defer buffer.deinit(std.testing.allocator);
    try runCli(std.testing.allocator, &.{}, buffer.writer(std.testing.allocator));
    try std.testing.expect(std.mem.indexOf(u8, buffer.items, "zigdesk commands") != null);
    try std.testing.expect(std.mem.indexOf(u8, buffer.items, "plugin new") != null);
}
