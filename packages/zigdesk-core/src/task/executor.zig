const std = @import("std");
const foundation = @import("zigdesk-foundation");

pub const AppError = foundation.AppError;

pub const TaskCompletion = struct {
    task_id: []const u8,
    success: bool,
    app_error: ?AppError = null,
};

pub const TaskRunner = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque) anyerror!void,
};

pub const TaskCompletionHandler = struct {
    ptr: *anyopaque,
    call: *const fn (ptr: *anyopaque, completion: TaskCompletion) void,

    pub fn dispatch(self: TaskCompletionHandler, completion: TaskCompletion) void {
        self.call(self.ptr, completion);
    }
};

const TaskCompletionOwned = struct {
    task_id: []u8,
    success: bool,
    app_error: ?AppError = null,
    handler: ?TaskCompletionHandler = null,

    fn toPublic(self: TaskCompletionOwned) TaskCompletion {
        return .{
            .task_id = self.task_id,
            .success = self.success,
            .app_error = self.app_error,
        };
    }

    fn deinit(self: *TaskCompletionOwned, allocator: std.mem.Allocator) void {
        allocator.free(self.task_id);
    }
};

const TaskJob = struct {
    executor: *TaskExecutor,
    task_id: []u8,
    runner: TaskRunner,
    handler: ?TaskCompletionHandler,
};

pub const TaskExecutor = struct {
    allocator: std.mem.Allocator,
    mutex: std.Thread.Mutex = .{},
    threads: std.ArrayListUnmanaged(std.Thread) = .empty,
    completions: std.ArrayListUnmanaged(TaskCompletionOwned) = .empty,
    next_task_id: u64 = 1,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.waitAll();
        _ = self.pumpCompletions() catch {};
        for (self.completions.items) |*completion| completion.deinit(self.allocator);
        self.completions.deinit(self.allocator);
        self.threads.deinit(self.allocator);
    }

    pub fn submit(self: *Self, runner: TaskRunner, handler: ?TaskCompletionHandler) ![]const u8 {
        const task_id = try std.fmt.allocPrint(self.allocator, "task_{d}", .{self.next_task_id});
        errdefer self.allocator.free(task_id);

        self.next_task_id += 1;

        const job = try self.allocator.create(TaskJob);
        errdefer self.allocator.destroy(job);

        job.* = .{
            .executor = self,
            .task_id = task_id,
            .runner = runner,
            .handler = handler,
        };

        const thread = try std.Thread.spawn(.{}, workerMain, .{job});
        try self.threads.append(self.allocator, thread);
        return task_id;
    }

    pub fn waitAll(self: *Self) void {
        for (self.threads.items) |thread| {
            thread.join();
        }
        self.threads.clearRetainingCapacity();
    }

    pub fn pumpCompletions(self: *Self) !usize {
        self.mutex.lock();
        var drained = self.completions;
        self.completions = .empty;
        self.mutex.unlock();

        defer drained.deinit(self.allocator);

        for (drained.items) |*completion| {
            if (completion.handler) |handler| {
                handler.dispatch(completion.toPublic());
            }
            completion.deinit(self.allocator);
        }

        return drained.items.len;
    }

    fn workerMain(job: *TaskJob) void {
        const allocator = job.executor.allocator;
        const result = job.runner.call(job.runner.ptr);

        const completion: TaskCompletionOwned = if (result) |_| .{
            .task_id = job.task_id,
            .success = true,
            .handler = job.handler,
        } else |err| .{
            .task_id = job.task_id,
            .success = false,
            .app_error = foundation.ErrorMapping.fromInternalError(err, .{}),
            .handler = job.handler,
        };

        job.executor.mutex.lock();
        job.executor.completions.append(allocator, completion) catch {
            var leaked_completion = completion;
            leaked_completion.deinit(allocator);
        };
        job.executor.mutex.unlock();

        allocator.destroy(job);
    }
};

test "task executor runs task and pumps completion callback" {
    const Worker = struct {
        value: *usize,

        fn run(ptr: *anyopaque) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            std.Thread.sleep(10 * std.time.ns_per_ms);
            self.value.* += 1;
        }
    };

    const Capture = struct {
        count: usize = 0,
        last_success: bool = false,

        fn handle(ptr: *anyopaque, completion: TaskCompletion) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.count += 1;
            self.last_success = completion.success;
        }
    };

    var executor = TaskExecutor.init(std.testing.allocator);
    defer executor.deinit();

    var value: usize = 0;
    var worker = Worker{ .value = &value };
    var capture = Capture{};

    const task_id = try executor.submit(.{ .ptr = @ptrCast(&worker), .call = Worker.run }, .{
        .ptr = @ptrCast(&capture),
        .call = Capture.handle,
    });

    try std.testing.expect(std.mem.startsWith(u8, task_id, "task_"));
    try std.testing.expectEqual(@as(usize, 0), try executor.pumpCompletions());

    executor.waitAll();
    try std.testing.expectEqual(@as(usize, 1), try executor.pumpCompletions());
    try std.testing.expectEqual(@as(usize, 1), value);
    try std.testing.expectEqual(@as(usize, 1), capture.count);
    try std.testing.expect(capture.last_success);
}

test "task executor maps failing task to structured error" {
    const Worker = struct {
        fn run(_: *anyopaque) !void {
            return error.TaskFailed;
        }
    };

    const Capture = struct {
        last_error: ?AppError = null,

        fn handle(ptr: *anyopaque, completion: TaskCompletion) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.last_error = completion.app_error;
        }
    };

    var executor = TaskExecutor.init(std.testing.allocator);
    defer executor.deinit();

    var capture = Capture{};
    _ = try executor.submit(.{ .ptr = @ptrFromInt(1), .call = Worker.run }, .{
        .ptr = @ptrCast(&capture),
        .call = Capture.handle,
    });

    executor.waitAll();
    _ = try executor.pumpCompletions();

    try std.testing.expect(capture.last_error != null);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.RUNTIME_TASK_FAILED, capture.last_error.?.code);
}
