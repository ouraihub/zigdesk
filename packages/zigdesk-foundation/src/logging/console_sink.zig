const std = @import("std");
const level_model = @import("level.zig");
const record_model = @import("record.zig");
const sink_model = @import("sink.zig");

pub const LogLevel = level_model.LogLevel;
pub const LogField = record_model.LogField;
pub const LogFieldValue = record_model.LogFieldValue;
pub const LogRecord = record_model.LogRecord;
pub const LogSink = sink_model.LogSink;

pub const ConsoleStyle = enum {
    pretty,
    compact,
    compatibility,
    json,
};

pub const EmitFn = *const fn (ctx: *anyopaque, to_stderr: bool, bytes: []const u8) anyerror!void;

pub const ConsoleSink = struct {
    min_level: LogLevel = .info,
    style: ConsoleStyle = .pretty,
    stderr_for_warn_and_error: bool = true,
    degraded: bool = false,
    dropped_records: usize = 0,
    emitter_ctx: ?*anyopaque = null,
    emitter_fn: ?EmitFn = null,

    const Self = @This();

    const vtable = LogSink.VTable{
        .write = writeErased,
        .flush = flushErased,
        .deinit = deinitErased,
        .name = nameErased,
    };

    pub fn init(min_level: LogLevel, style: ConsoleStyle) Self {
        return .{
            .min_level = min_level,
            .style = style,
        };
    }

    pub fn setEmitter(self: *Self, ctx: *anyopaque, emit_fn: EmitFn) void {
        self.emitter_ctx = ctx;
        self.emitter_fn = emit_fn;
    }

    pub fn asLogSink(self: *Self) LogSink {
        return .{
            .ptr = @ptrCast(self),
            .vtable = &vtable,
        };
    }

    pub fn deinit(_: *Self) void {}

    pub fn flush(_: *Self) void {}

    pub fn write(self: *Self, record: *const LogRecord) void {
        if (!self.min_level.allows(record.level)) {
            return;
        }

        var rendered: std.ArrayListUnmanaged(u8) = .empty;
        defer rendered.deinit(std.heap.page_allocator);

        self.renderRecord(record, &rendered) catch {
            self.degraded = true;
            self.dropped_records += 1;
            return;
        };

        const to_stderr = self.stderr_for_warn_and_error and
            (@intFromEnum(record.level) >= @intFromEnum(LogLevel.warn));

        self.emit(to_stderr, rendered.items) catch {
            self.degraded = true;
            self.dropped_records += 1;
        };
    }

    fn renderRecord(self: *Self, record: *const LogRecord, buffer: *std.ArrayListUnmanaged(u8)) !void {
        const writer = buffer.writer(std.heap.page_allocator);

        switch (self.style) {
            .json => {
                try record.writeJson(writer);
            },
            .compact => {
                try renderCompactRecord(writer, record);
            },
            .compatibility => {
                if (!try renderCompatibilityRecord(writer, record)) {
                    try renderCompactRecord(writer, record);
                }
            },
            .pretty => {
                try writer.print("{d} | {s: >5} | {s} | {s}", .{
                    record.ts_unix_ms,
                    record.level.asText(),
                    record.subsystem,
                    record.message,
                });
                try appendContext(writer, record);
                try appendFieldPairs(writer, record.fields);
            },
        }

        try writer.writeByte('\n');
    }

    fn emit(self: *Self, to_stderr: bool, bytes: []const u8) !void {
        if (self.emitter_fn) |emit_fn| {
            return emit_fn(self.emitter_ctx.?, to_stderr, bytes);
        }

        var local_buffer: [4096]u8 = undefined;
        if (to_stderr) {
            var stderr_writer = std.fs.File.stderr().writer(&local_buffer);
            try stderr_writer.interface.writeAll(bytes);
            try stderr_writer.interface.flush();
        } else {
            var stdout_writer = std.fs.File.stdout().writer(&local_buffer);
            try stdout_writer.interface.writeAll(bytes);
            try stdout_writer.interface.flush();
        }
    }

    fn writeErased(ptr: *anyopaque, record: *const LogRecord) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.write(record);
    }

    fn flushErased(ptr: *anyopaque) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.flush();
    }

    fn deinitErased(ptr: *anyopaque) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.deinit();
    }

    fn nameErased(_: *anyopaque) []const u8 {
        return "console";
    }
};

fn appendContext(writer: anytype, record: *const LogRecord) !void {
    if (record.trace_id) |trace_id| {
        try writer.print(" trace={s}", .{trace_id});
    }
    if (record.request_id) |request_id| {
        try writer.print(" request={s}", .{request_id});
    }
    if (record.error_code) |error_code| {
        try writer.print(" error_code={s}", .{error_code});
    }
    if (record.duration_ms) |duration_ms| {
        try writer.print(" duration_ms={d}", .{duration_ms});
    }
}

fn renderCompactRecord(writer: anytype, record: *const LogRecord) !void {
    try writer.print("[{s}] {s}: {s}", .{ record.level.asText(), record.subsystem, record.message });
    try appendContext(writer, record);
    try appendFieldPairs(writer, record.fields);
}

fn renderCompatibilityRecord(writer: anytype, record: *const LogRecord) !bool {
    const trace_id = record.trace_id orelse return false;
    const duration_ms = record.duration_ms orelse return false;

    if (trace_id.len == 0) {
        return false;
    }

    try writer.print("TraceId:{s}|ME:{s}|RT:{d}|BT:{s}|ET:{s}", .{
        trace_id,
        record.subsystem,
        duration_ms,
        compatibilityThresholdCode(record.fields),
        compatibilityErrorType(record),
    });
    return true;
}

fn compatibilityThresholdCode(fields: []const LogField) []const u8 {
    if (findFieldValue(fields, "thresholdExceeded")) |value| {
        return switch (value) {
            .bool => |flag| if (flag) "Y" else "N",
            else => "N",
        };
    }

    if (findFieldValue(fields, "threshold_exceeded")) |value| {
        return switch (value) {
            .bool => |flag| if (flag) "Y" else "N",
            else => "N",
        };
    }

    return "N";
}

fn compatibilityErrorType(record: *const LogRecord) []const u8 {
    const error_code = record.error_code orelse
        findStringField(record.fields, "errorCode") orelse
        findStringField(record.fields, "error_code");

    if (error_code) |code| {
        return compatibilityErrorCodeType(code);
    }

    return switch (record.level) {
        .trace, .debug, .info, .silent => "N",
        .warn => "B",
        .@"error", .fatal => "S",
    };
}

fn compatibilityErrorCodeType(error_code: []const u8) []const u8 {
    if (std.mem.startsWith(u8, error_code, "AUTHORITY_")) {
        return "A";
    }

    if (std.mem.startsWith(u8, error_code, "VALIDATION_") or
        std.mem.indexOf(u8, error_code, "INVALID") != null or
        std.mem.indexOf(u8, error_code, "UNKNOWN_FIELD") != null or
        std.mem.indexOf(u8, error_code, "TYPE_MISMATCH") != null or
        std.mem.indexOf(u8, error_code, "OUT_OF_RANGE") != null)
    {
        return "V";
    }

    if (std.mem.endsWith(u8, error_code, "_NOT_FOUND") or
        std.mem.endsWith(u8, error_code, "_ALREADY_EXISTS") or
        std.mem.endsWith(u8, error_code, "_NOT_ALLOWED") or
        std.mem.endsWith(u8, error_code, "_MISSING") or
        std.mem.endsWith(u8, error_code, "_CANCELLED"))
    {
        return "B";
    }

    return "S";
}

fn findFieldValue(fields: []const LogField, key: []const u8) ?LogFieldValue {
    for (fields) |field| {
        if (std.mem.eql(u8, field.key, key)) {
            return field.value;
        }
    }

    return null;
}

fn findStringField(fields: []const LogField, key: []const u8) ?[]const u8 {
    const value = findFieldValue(fields, key) orelse return null;
    return switch (value) {
        .string => |text| text,
        else => null,
    };
}

fn appendFieldPairs(writer: anytype, fields: []const LogField) !void {
    for (fields) |field| {
        try writer.print(" {s}=", .{field.key});
        try appendFieldValue(writer, field.value);
    }
}

fn appendFieldValue(writer: anytype, value: LogFieldValue) !void {
    switch (value) {
        .string => |text| try writer.print("\"{s}\"", .{text}),
        .int => |number| try writer.print("{}", .{number}),
        .uint => |number| try writer.print("{}", .{number}),
        .float => |number| try writer.print("{}", .{number}),
        .bool => |flag| try writer.writeAll(if (flag) "true" else "false"),
        .null => try writer.writeAll("null"),
    }
}

fn expectRenderedStdout(style: ConsoleStyle, record: LogRecord, expected: []const u8) !void {
    const Capture = struct {
        allocator: std.mem.Allocator,
        stdout: std.ArrayListUnmanaged(u8) = .empty,

        fn deinit(self: *@This()) void {
            self.stdout.deinit(self.allocator);
        }

        fn emit(ptr: *anyopaque, _: bool, bytes: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            try self.stdout.appendSlice(self.allocator, bytes);
        }
    };

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    var sink = ConsoleSink.init(.trace, style);
    sink.stderr_for_warn_and_error = false;
    sink.setEmitter(&capture, Capture.emit);
    sink.write(&record);

    try std.testing.expectEqualStrings(expected, capture.stdout.items);
}

test "console sink renders json and routes errors to stderr" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        stdout: std.ArrayListUnmanaged(u8) = .empty,
        stderr: std.ArrayListUnmanaged(u8) = .empty,

        fn deinit(self: *@This()) void {
            self.stdout.deinit(self.allocator);
            self.stderr.deinit(self.allocator);
        }

        fn emit(ptr: *anyopaque, to_stderr: bool, bytes: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            if (to_stderr) {
                try self.stderr.appendSlice(self.allocator, bytes);
            } else {
                try self.stdout.appendSlice(self.allocator, bytes);
            }
        }
    };

    var capture = Capture{ .allocator = std.testing.allocator };
    defer capture.deinit();

    var sink = ConsoleSink.init(.trace, .json);
    sink.setEmitter(&capture, Capture.emit);

    const record = LogRecord{
        .ts_unix_ms = 10,
        .level = .@"error",
        .subsystem = "runtime/dispatch",
        .message = "command failed",
        .trace_id = "trc_01",
    };
    sink.write(&record);

    try std.testing.expectEqual(@as(usize, 0), capture.stdout.items.len);
    try std.testing.expect(std.mem.indexOf(u8, capture.stderr.items, "\"level\":\"error\"") != null);
}

test "console sink pretty and compact output differ" {
    const Capture = struct {
        allocator: std.mem.Allocator,
        stdout: std.ArrayListUnmanaged(u8) = .empty,

        fn deinit(self: *@This()) void {
            self.stdout.deinit(self.allocator);
        }

        fn emit(ptr: *anyopaque, _: bool, bytes: []const u8) !void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            try self.stdout.appendSlice(self.allocator, bytes);
        }
    };

    const record = LogRecord{
        .ts_unix_ms = 22,
        .level = .info,
        .subsystem = "config",
        .message = "field updated",
        .fields = &.{LogField.string("path", "gateway.port")},
    };

    var pretty_capture = Capture{ .allocator = std.testing.allocator };
    defer pretty_capture.deinit();
    var pretty_sink = ConsoleSink.init(.trace, .pretty);
    pretty_sink.setEmitter(&pretty_capture, Capture.emit);
    pretty_sink.write(&record);

    var compact_capture = Capture{ .allocator = std.testing.allocator };
    defer compact_capture.deinit();
    var compact_sink = ConsoleSink.init(.trace, .compact);
    compact_sink.setEmitter(&compact_capture, Capture.emit);
    compact_sink.write(&record);

    try std.testing.expect(std.mem.indexOf(u8, pretty_capture.stdout.items, "| config | field updated") != null);
    try std.testing.expect(std.mem.indexOf(u8, compact_capture.stdout.items, "[info] config: field updated") != null);
}

test "console sink compatibility renders operation success" {
    const record = LogRecord{
        .ts_unix_ms = 23,
        .level = .info,
        .subsystem = "core/invoke",
        .message = "invoke completed",
        .trace_id = "trc_01",
        .duration_ms = 42,
    };

    try expectRenderedStdout(
        .compatibility,
        record,
        "TraceId:trc_01|ME:core/invoke|RT:42|BT:N|ET:N\n",
    );
}

test "console sink compatibility renders operation failure" {
    const record = LogRecord{
        .ts_unix_ms = 24,
        .level = .@"error",
        .subsystem = "core/invoke",
        .message = "invoke failed",
        .trace_id = "trc_02",
        .duration_ms = 9,
        .fields = &.{
            LogField.string("errorCode", "AUTHORITY_DENIED"),
            LogField.boolean("threshold_exceeded", true),
        },
    };

    try expectRenderedStdout(
        .compatibility,
        record,
        "TraceId:trc_02|ME:core/invoke|RT:9|BT:Y|ET:A\n",
    );
}

test "console sink compatibility falls back to compact output without operation semantics" {
    const record = LogRecord{
        .ts_unix_ms = 25,
        .level = .info,
        .subsystem = "config",
        .message = "field updated",
        .trace_id = "trc_03",
        .fields = &.{LogField.string("path", "gateway.port")},
    };

    try expectRenderedStdout(
        .compatibility,
        record,
        "[info] config: field updated trace=trc_03 path=\"gateway.port\"\n",
    );
}
