const std = @import("std");

pub const MODULE_NAME = "cli";

pub const command = @import("command.zig");
pub const info = @import("info.zig");
pub const doctor = @import("doctor.zig");
pub const project = @import("project.zig");
pub const init_cmd = @import("init.zig");
pub const build_cmd = @import("build_cmd.zig");
pub const dev_cmd = @import("dev.zig");
pub const bundle_cmd = @import("bundle_cmd.zig");
pub const plugin_new_cmd = @import("plugin_new.zig");
pub const main = @import("main.zig");

pub const CommandKind = command.CommandKind;
pub const CliCommand = command.CliCommand;
pub const parseCommand = command.parseCommand;
pub const ProjectSummary = info.ProjectSummary;
pub const inspectProject = info.inspectProject;
pub const DoctorStatus = doctor.DoctorStatus;
pub const DoctorCheck = doctor.DoctorCheck;
pub const DoctorReport = doctor.DoctorReport;
pub const runDoctor = doctor.runDoctor;
pub const LoadedProject = project.LoadedProject;
pub const loadProject = project.loadProject;
pub const TemplateKind = init_cmd.TemplateKind;
pub const runInit = init_cmd.runInit;
pub const BuildReport = build_cmd.BuildReport;
pub const runBuild = build_cmd.runBuild;
pub const DevReport = dev_cmd.DevReport;
pub const runDev = dev_cmd.runDev;
pub const BundleReport = bundle_cmd.BundleReport;
pub const runBundle = bundle_cmd.runBundle;
pub const PluginNewReport = plugin_new_cmd.PluginNewReport;
pub const runPluginNew = plugin_new_cmd.runPluginNew;
pub const runCli = main.runCli;

test {
    std.testing.refAllDecls(@This());
}

test "cli root exports parser and reports" {
    try std.testing.expectEqualStrings("cli", MODULE_NAME);
    try std.testing.expect(parseCommand(&.{"info"}).kind == .info);
}
