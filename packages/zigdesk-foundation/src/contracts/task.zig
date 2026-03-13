pub const TaskAccepted = struct {
    accepted: bool = true,
    task_id: []const u8,
    state: []const u8,
};

const std = @import("std");

test "task acceptance defaults to accepted" {
    const accepted = TaskAccepted{
        .task_id = "task_01",
        .state = "queued",
    };

    try std.testing.expect(accepted.accepted);
    try std.testing.expectEqualStrings("task_01", accepted.task_id);
    try std.testing.expectEqualStrings("queued", accepted.state);
}
