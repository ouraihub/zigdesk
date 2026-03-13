//! zigdesk-foundation - shared infrastructure layer for zigdesk.

const std = @import("std");

pub const PACKAGE_NAME = "zigdesk-foundation";
pub const PACKAGE_VERSION = "0.1.0";

pub const error_model = @import("error/root.zig");
pub const contracts = @import("contracts/root.zig");
pub const logging = @import("logging/root.zig");
pub const validation = @import("validation/root.zig");

pub const ErrorCodes = error_model.codes;
pub const AppError = error_model.app_error.AppError;
pub const ErrorDomain = error_model.Domain;
pub const MappingContext = error_model.MappingContext;
pub const InternalErrorKind = error_model.InternalErrorKind;
pub const ErrorMapping = error_model.mapping;
pub const Envelope = contracts.envelope.Envelope;
pub const EnvelopeMeta = contracts.envelope.EnvelopeMeta;
pub const TaskAccepted = contracts.task.TaskAccepted;
pub const LogLevel = logging.LogLevel;
pub const LogField = logging.LogField;
pub const LogFieldValue = logging.LogFieldValue;
pub const LogRecord = logging.LogRecord;
pub const LogSink = logging.LogSink;
pub const MemorySink = logging.MemorySink;
pub const StoredLogRecord = logging.StoredLogRecord;
pub const ConsoleStyle = logging.ConsoleStyle;
pub const ConsoleSink = logging.ConsoleSink;
pub const JsonlFileSink = logging.JsonlFileSink;
pub const MultiSink = logging.MultiSink;
pub const RedactMode = logging.RedactMode;
pub const Logger = logging.Logger;
pub const LoggerOptions = logging.LoggerOptions;
pub const TraceContext = logging.TraceContext;
pub const TraceContextProvider = logging.TraceContextProvider;
pub const SubsystemLogger = logging.SubsystemLogger;
pub const ValidationIssue = validation.ValidationIssue;
pub const ValidationSeverity = validation.ValidationSeverity;
pub const ValidationReport = validation.ValidationReport;
pub const ValidationMode = validation.ValidationMode;
pub const ValueKind = validation.ValueKind;
pub const ValidationField = validation.ValidationField;
pub const ValidationValue = validation.ValidationValue;
pub const ValidationRule = validation.ValidationRule;
pub const RuleContext = validation.RuleContext;
pub const FieldDefinition = validation.FieldDefinition;
pub const ValidatorOptions = validation.ValidatorOptions;
pub const Validator = validation.Validator;

test {
    std.testing.refAllDecls(@This());
}

test "foundation module scaffold exports are available" {
    try std.testing.expectEqualStrings("zigdesk-foundation", PACKAGE_NAME);
    try std.testing.expectEqualStrings("error", error_model.MODULE_NAME);
    try std.testing.expectEqualStrings("contracts", contracts.MODULE_NAME);
    try std.testing.expectEqualStrings("logging", logging.MODULE_NAME);
    try std.testing.expectEqualStrings("validation", validation.MODULE_NAME);
}

test "foundation smoke: error and envelope work together" {
    const ExampleResult = struct {
        ok: bool,
    };
    const ExampleEnvelope = Envelope(ExampleResult);

    const app_error = ErrorMapping.validationFailed(
        "request validation failed",
        "{\"issues\":[]}",
    );
    const envelope = ExampleEnvelope.failure(app_error, .{
        .request_id = "req_smoke_01",
        .trace_id = "trc_smoke_01",
    });

    try std.testing.expect(!envelope.ok);
    try std.testing.expect(envelope.app_error != null);
    try std.testing.expectEqualStrings(ErrorCodes.VALIDATION_FAILED, envelope.app_error.?.code);
    try std.testing.expect(envelope.isValid());
}

test "foundation smoke: logger writes to memory sink" {
    var memory_sink = MemorySink.init(std.testing.allocator, 4);
    defer memory_sink.deinit();

    var logger = Logger.init(memory_sink.asLogSink(), .info);
    defer logger.deinit();

    logger.child("foundation").info("smoke log", &.{
        LogField.string("scope", "root"),
    });

    try std.testing.expectEqual(@as(usize, 1), memory_sink.count());
    try std.testing.expectEqualStrings("smoke log", memory_sink.latest().?.message);
}

test "foundation smoke: validator catches bad config" {
    const definitions = [_]FieldDefinition{
        .{
            .key = "port",
            .required = true,
            .value_kind = .integer,
            .rules = &.{.{ .int_range = .{ .min = 1, .max = 65535 } }},
        },
    };
    const input = [_]ValidationField{
        .{ .key = "port", .value = .{ .integer = 0 } },
    };

    const validator = Validator.init(std.testing.allocator, definitions[0..], .{
        .mode = .config_write,
        .field_path_prefix = "app",
    });

    var report = try validator.validateObject(input[0..]);
    defer report.deinit();

    try std.testing.expect(!report.isOk());
    try std.testing.expectEqualStrings("VALUE_OUT_OF_RANGE", report.primaryIssue().?.code);
}
