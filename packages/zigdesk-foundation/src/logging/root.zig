const std = @import("std");

pub const MODULE_NAME = "logging";

pub const ModuleStage = enum {
    scaffold,
};

pub const MODULE_STAGE: ModuleStage = .scaffold;

pub const level = @import("level.zig");
pub const record = @import("record.zig");
pub const sink = @import("sink.zig");
pub const memory_sink = @import("memory_sink.zig");
pub const console_sink = @import("console_sink.zig");
pub const file_sink = @import("file_sink.zig");
pub const multi_sink = @import("multi_sink.zig");
pub const redact = @import("redact.zig");
pub const logger = @import("logger.zig");

pub const LogLevel = level.LogLevel;
pub const LogField = record.LogField;
pub const LogFieldValue = record.LogFieldValue;
pub const LogRecord = record.LogRecord;
pub const LogSink = sink.LogSink;
pub const MemorySink = memory_sink.MemorySink;
pub const StoredLogRecord = memory_sink.StoredLogRecord;
pub const ConsoleStyle = console_sink.ConsoleStyle;
pub const ConsoleSink = console_sink.ConsoleSink;
pub const JsonlFileSink = file_sink.JsonlFileSink;
pub const MultiSink = multi_sink.MultiSink;
pub const RedactMode = redact.RedactMode;
pub const Logger = logger.Logger;
pub const LoggerOptions = logger.LoggerOptions;
pub const TraceContext = logger.TraceContext;
pub const TraceContextProvider = logger.TraceContextProvider;
pub const SubsystemLogger = logger.SubsystemLogger;

test {
    std.testing.refAllDecls(@This());
}

test "logging module exports are available" {
    try std.testing.expectEqualStrings("logging", MODULE_NAME);
    try std.testing.expectEqualStrings("info", LogLevel.info.asText());
    try std.testing.expect(ConsoleStyle.pretty == .pretty);
    try std.testing.expect(ConsoleStyle.compatibility == .compatibility);
    try std.testing.expect(RedactMode.safe == .safe);
}
