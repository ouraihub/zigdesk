const std = @import("std");

pub const MODULE_NAME = "runtime-native";

pub const ModuleStage = enum {
    windows_skeleton,
};

pub const MODULE_STAGE: ModuleStage = .windows_skeleton;

pub const mock = @import("mock/root.zig");
pub const windows = @import("windows/root.zig");

pub const MockRuntime = mock.MockRuntime;
pub const MockWindow = mock.MockWindow;
pub const MockLogEntry = mock.MockLogEntry;
pub const MockLogKind = mock.MockLogKind;
pub const WindowsRuntime = windows.WindowsRuntime;
pub const WindowsWindow = windows.WindowsWindow;
pub const buildDiagnosticsSnapshotAlloc = windows.buildDiagnosticsSnapshotAlloc;

test {
    std.testing.refAllDecls(@This());
}

test "runtime-native exports mock runtime" {
    try std.testing.expectEqualStrings("runtime-native", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .windows_skeleton);
    try std.testing.expectEqualStrings("mock", mock.MODULE_NAME);
    try std.testing.expectEqualStrings("windows", windows.MODULE_NAME);
}
