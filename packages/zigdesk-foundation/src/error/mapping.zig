const std = @import("std");
const app_error_model = @import("app_error.zig");
const code = @import("codes.zig");

pub const AppError = app_error_model.AppError;

pub const Domain = enum {
    core,
    validation,
    config,
    runtime,
    authority,
    plugin,
    window,
    ipc,
    bundle,
    logging,
};

pub const MappingContext = struct {
    message: ?[]const u8 = null,
    user_message: ?[]const u8 = null,
    target: ?[]const u8 = null,
    details_json: ?[]const u8 = null,
    retryable: ?bool = null,
};

pub const InternalErrorKind = enum {
    invalid_request,
    method_not_found,
    method_not_allowed,
    timeout,
    validation_failed,
    validation_unknown_field,
    validation_type_mismatch,
    validation_value_out_of_range,
    validation_note_already_exists,
    validation_note_not_found,
    validation_risk_confirmation_required,
    config_load_failed,
    config_parse_failed,
    config_field_unknown,
    config_write_failed,
    config_migration_failed,
    runtime_task_not_found,
    runtime_task_cancelled,
    runtime_task_failed,
    runtime_shutting_down,
    authority_denied,
    authority_scope_denied,
    authority_path_not_allowed,
    authority_command_not_allowed,
    plugin_not_found,
    plugin_setup_failed,
    plugin_config_invalid,
    window_not_found,
    window_already_exists,
    window_operation_failed,
    ipc_invalid_message,
    ipc_serialization_failed,
    ipc_channel_closed,
    bundle_build_failed,
    bundle_resource_missing,
    logging_write_failed,
    internal,
};

const KnownErrorName = enum {
    InvalidRequest,
    InvalidParams,
    MethodNotFound,
    MethodNotAllowed,
    Timeout,
    RequestTimeout,
    ConnectionTimedOut,
    ValidationError,
    ValidationFailed,
    ValidationUnknownField,
    UnknownField,
    ValidationTypeMismatch,
    TypeMismatch,
    ValidationValueOutOfRange,
    ValueOutOfRange,
    NoteAlreadyExists,
    NoteNotFound,
    ValidationRiskConfirmationRequired,
    RiskConfirmationRequired,
    ConfigLoadFailed,
    ConfigParseFailed,
    ConfigFieldUnknown,
    ConfigWriteFailed,
    ConfigMigrationFailed,
    TaskNotFound,
    TaskCancelled,
    TaskFailed,
    ShuttingDown,
    AuthorityDenied,
    ScopeDenied,
    PathNotAllowed,
    CommandNotAllowed,
    PluginNotFound,
    PluginSetupFailed,
    PluginConfigInvalid,
    WindowNotFound,
    WindowAlreadyExists,
    WindowOperationFailed,
    InvalidMessage,
    SerializationFailed,
    ChannelClosed,
    BundleBuildFailed,
    ResourceMissing,
    LoggingWriteFailed,
    InternalError,
};

const ErrorDescriptor = struct {
    code: []const u8,
    message: []const u8,
    user_message: ?[]const u8,
    retryable: bool,
};

pub fn hasKnownCodePrefix(error_code: []const u8) bool {
    return domainForCode(error_code) != null;
}

pub fn domainForCode(error_code: []const u8) ?Domain {
    if (std.mem.startsWith(u8, error_code, "CORE_")) return .core;
    if (std.mem.startsWith(u8, error_code, "VALIDATION_")) return .validation;
    if (std.mem.startsWith(u8, error_code, "CONFIG_")) return .config;
    if (std.mem.startsWith(u8, error_code, "RUNTIME_")) return .runtime;
    if (std.mem.startsWith(u8, error_code, "AUTHORITY_")) return .authority;
    if (std.mem.startsWith(u8, error_code, "PLUGIN_")) return .plugin;
    if (std.mem.startsWith(u8, error_code, "WINDOW_")) return .window;
    if (std.mem.startsWith(u8, error_code, "IPC_")) return .ipc;
    if (std.mem.startsWith(u8, error_code, "BUNDLE_")) return .bundle;
    if (std.mem.startsWith(u8, error_code, "LOGGING_")) return .logging;
    return null;
}

pub fn kindForErrorName(error_name: []const u8) ?InternalErrorKind {
    const known = std.meta.stringToEnum(KnownErrorName, error_name) orelse return null;

    return switch (known) {
        .InvalidRequest, .InvalidParams => .invalid_request,
        .MethodNotFound => .method_not_found,
        .MethodNotAllowed => .method_not_allowed,
        .Timeout, .RequestTimeout, .ConnectionTimedOut => .timeout,
        .ValidationError, .ValidationFailed => .validation_failed,
        .ValidationUnknownField, .UnknownField => .validation_unknown_field,
        .ValidationTypeMismatch, .TypeMismatch => .validation_type_mismatch,
        .ValidationValueOutOfRange, .ValueOutOfRange => .validation_value_out_of_range,
        .NoteAlreadyExists => .validation_note_already_exists,
        .NoteNotFound => .validation_note_not_found,
        .ValidationRiskConfirmationRequired, .RiskConfirmationRequired => .validation_risk_confirmation_required,
        .ConfigLoadFailed => .config_load_failed,
        .ConfigParseFailed => .config_parse_failed,
        .ConfigFieldUnknown => .config_field_unknown,
        .ConfigWriteFailed => .config_write_failed,
        .ConfigMigrationFailed => .config_migration_failed,
        .TaskNotFound => .runtime_task_not_found,
        .TaskCancelled => .runtime_task_cancelled,
        .TaskFailed => .runtime_task_failed,
        .ShuttingDown => .runtime_shutting_down,
        .AuthorityDenied => .authority_denied,
        .ScopeDenied => .authority_scope_denied,
        .PathNotAllowed => .authority_path_not_allowed,
        .CommandNotAllowed => .authority_command_not_allowed,
        .PluginNotFound => .plugin_not_found,
        .PluginSetupFailed => .plugin_setup_failed,
        .PluginConfigInvalid => .plugin_config_invalid,
        .WindowNotFound => .window_not_found,
        .WindowAlreadyExists => .window_already_exists,
        .WindowOperationFailed => .window_operation_failed,
        .InvalidMessage => .ipc_invalid_message,
        .SerializationFailed => .ipc_serialization_failed,
        .ChannelClosed => .ipc_channel_closed,
        .BundleBuildFailed => .bundle_build_failed,
        .ResourceMissing => .bundle_resource_missing,
        .LoggingWriteFailed => .logging_write_failed,
        .InternalError => .internal,
    };
}

fn descriptorForKind(kind: InternalErrorKind) ErrorDescriptor {
    return switch (kind) {
        .invalid_request => .{ .code = code.CORE_INVALID_REQUEST, .message = "invalid request", .user_message = "请求格式无效", .retryable = false },
        .method_not_found => .{ .code = code.CORE_METHOD_NOT_FOUND, .message = "method not found", .user_message = "请求的方法不存在", .retryable = false },
        .method_not_allowed => .{ .code = code.CORE_METHOD_NOT_ALLOWED, .message = "method not allowed", .user_message = "当前入口不允许调用该方法", .retryable = false },
        .timeout => .{ .code = code.CORE_TIMEOUT, .message = "request timed out", .user_message = "请求处理超时", .retryable = true },
        .validation_failed => .{ .code = code.VALIDATION_FAILED, .message = "request validation failed", .user_message = "输入参数不符合要求", .retryable = false },
        .validation_unknown_field => .{ .code = code.VALIDATION_UNKNOWN_FIELD, .message = "unknown field", .user_message = "存在未识别的输入字段", .retryable = false },
        .validation_type_mismatch => .{ .code = code.VALIDATION_TYPE_MISMATCH, .message = "type mismatch", .user_message = "输入字段类型不正确", .retryable = false },
        .validation_value_out_of_range => .{ .code = code.VALIDATION_VALUE_OUT_OF_RANGE, .message = "value out of range", .user_message = "输入值超出允许范围", .retryable = false },
        .validation_note_already_exists => .{ .code = code.VALIDATION_NOTE_ALREADY_EXISTS, .message = "note path already exists", .user_message = "目标笔记已存在", .retryable = false },
        .validation_note_not_found => .{ .code = code.VALIDATION_NOTE_NOT_FOUND, .message = "note document not found", .user_message = "指定笔记不存在", .retryable = false },
        .validation_risk_confirmation_required => .{ .code = code.VALIDATION_RISK_CONFIRMATION_REQUIRED, .message = "risk confirmation required", .user_message = "该操作需要风险确认", .retryable = false },
        .config_load_failed => .{ .code = code.CONFIG_LOAD_FAILED, .message = "config load failed", .user_message = "配置加载失败", .retryable = false },
        .config_parse_failed => .{ .code = code.CONFIG_PARSE_FAILED, .message = "config parse failed", .user_message = "配置解析失败", .retryable = false },
        .config_field_unknown => .{ .code = code.CONFIG_FIELD_UNKNOWN, .message = "config field unknown", .user_message = "配置字段不存在", .retryable = false },
        .config_write_failed => .{ .code = code.CONFIG_WRITE_FAILED, .message = "config write failed", .user_message = "配置写入失败", .retryable = false },
        .config_migration_failed => .{ .code = code.CONFIG_MIGRATION_FAILED, .message = "config migration failed", .user_message = "配置迁移失败", .retryable = false },
        .runtime_task_not_found => .{ .code = code.RUNTIME_TASK_NOT_FOUND, .message = "task not found", .user_message = "任务不存在", .retryable = false },
        .runtime_task_cancelled => .{ .code = code.RUNTIME_TASK_CANCELLED, .message = "task cancelled", .user_message = "任务已取消", .retryable = false },
        .runtime_task_failed => .{ .code = code.RUNTIME_TASK_FAILED, .message = "task failed", .user_message = "任务执行失败", .retryable = false },
        .runtime_shutting_down => .{ .code = code.RUNTIME_SHUTTING_DOWN, .message = "runtime shutting down", .user_message = "系统正在关闭，暂时无法处理请求", .retryable = true },
        .authority_denied => .{ .code = code.AUTHORITY_DENIED, .message = "authority denied", .user_message = "当前上下文无权执行该操作", .retryable = false },
        .authority_scope_denied => .{ .code = code.AUTHORITY_SCOPE_DENIED, .message = "scope denied", .user_message = "请求参数超出允许范围", .retryable = false },
        .authority_path_not_allowed => .{ .code = code.AUTHORITY_PATH_NOT_ALLOWED, .message = "path not allowed", .user_message = "访问路径不被允许", .retryable = false },
        .authority_command_not_allowed => .{ .code = code.AUTHORITY_COMMAND_NOT_ALLOWED, .message = "command not allowed", .user_message = "该命令不被允许执行", .retryable = false },
        .plugin_not_found => .{ .code = code.PLUGIN_NOT_FOUND, .message = "plugin not found", .user_message = "插件不存在", .retryable = false },
        .plugin_setup_failed => .{ .code = code.PLUGIN_SETUP_FAILED, .message = "plugin setup failed", .user_message = "插件初始化失败", .retryable = false },
        .plugin_config_invalid => .{ .code = code.PLUGIN_CONFIG_INVALID, .message = "plugin config invalid", .user_message = "插件配置无效", .retryable = false },
        .window_not_found => .{ .code = code.WINDOW_NOT_FOUND, .message = "window not found", .user_message = "窗口不存在", .retryable = false },
        .window_already_exists => .{ .code = code.WINDOW_ALREADY_EXISTS, .message = "window already exists", .user_message = "窗口已存在", .retryable = false },
        .window_operation_failed => .{ .code = code.WINDOW_OPERATION_FAILED, .message = "window operation failed", .user_message = "窗口操作失败", .retryable = false },
        .ipc_invalid_message => .{ .code = code.IPC_INVALID_MESSAGE, .message = "invalid ipc message", .user_message = "IPC 消息无效", .retryable = false },
        .ipc_serialization_failed => .{ .code = code.IPC_SERIALIZATION_FAILED, .message = "ipc serialization failed", .user_message = "IPC 序列化失败", .retryable = false },
        .ipc_channel_closed => .{ .code = code.IPC_CHANNEL_CLOSED, .message = "ipc channel closed", .user_message = "IPC 通道已关闭", .retryable = false },
        .bundle_build_failed => .{ .code = code.BUNDLE_BUILD_FAILED, .message = "bundle build failed", .user_message = "构建发布产物失败", .retryable = false },
        .bundle_resource_missing => .{ .code = code.BUNDLE_RESOURCE_MISSING, .message = "bundle resource missing", .user_message = "发布资源缺失", .retryable = false },
        .logging_write_failed => .{ .code = code.LOGGING_WRITE_FAILED, .message = "logging write failed", .user_message = "日志写入失败", .retryable = true },
        .internal => .{ .code = code.CORE_INTERNAL_ERROR, .message = "internal error", .user_message = "发生内部错误", .retryable = false },
    };
}

pub fn fromKind(kind: InternalErrorKind, context: MappingContext) AppError {
    const descriptor = descriptorForKind(kind);

    var app_error = AppError.init(
        descriptor.code,
        context.message orelse descriptor.message,
    ).withRetryable(context.retryable orelse descriptor.retryable);

    if (context.user_message orelse descriptor.user_message) |user_message| {
        app_error = app_error.withUserMessage(user_message);
    }
    if (context.target) |target| {
        app_error = app_error.withTarget(target);
    }
    if (context.details_json) |details_json| {
        app_error = app_error.withDetailsJson(details_json);
    }

    return app_error;
}

pub fn fromErrorName(error_name: []const u8, context: MappingContext) AppError {
    if (kindForErrorName(error_name)) |kind| {
        return fromKind(kind, context);
    }

    var fallback_context = context;
    if (fallback_context.message == null) {
        fallback_context.message = error_name;
    }

    return fromKind(.internal, fallback_context);
}

pub fn fromInternalError(err: anytype, context: MappingContext) AppError {
    return fromErrorName(@errorName(err), context);
}

pub fn internal(message: []const u8) AppError {
    return fromKind(.internal, .{ .message = message });
}

pub fn methodNotFound(method: []const u8) AppError {
    return fromKind(.method_not_found, .{ .target = method });
}

pub fn timeout(message: []const u8) AppError {
    return fromKind(.timeout, .{ .message = message });
}

pub fn validationFailed(message: []const u8, details_json: ?[]const u8) AppError {
    return fromKind(.validation_failed, .{
        .message = message,
        .details_json = details_json,
    });
}

pub fn authorityDenied(message: ?[]const u8, target: ?[]const u8) AppError {
    return fromKind(.authority_denied, .{
        .message = message,
        .target = target,
    });
}

pub fn pluginNotFound(target: []const u8) AppError {
    return fromKind(.plugin_not_found, .{ .target = target });
}

pub fn windowNotFound(target: []const u8) AppError {
    return fromKind(.window_not_found, .{ .target = target });
}

pub fn ipcInvalidMessage(message: ?[]const u8) AppError {
    return fromKind(.ipc_invalid_message, .{ .message = message });
}

test "known code prefixes map to expected domains" {
    try std.testing.expect(hasKnownCodePrefix(code.CORE_INTERNAL_ERROR));
    try std.testing.expect(hasKnownCodePrefix(code.VALIDATION_FAILED));
    try std.testing.expect(hasKnownCodePrefix(code.CONFIG_WRITE_FAILED));
    try std.testing.expect(hasKnownCodePrefix(code.RUNTIME_TASK_FAILED));
    try std.testing.expect(hasKnownCodePrefix(code.AUTHORITY_DENIED));
    try std.testing.expect(hasKnownCodePrefix(code.BUNDLE_BUILD_FAILED));
    try std.testing.expect(!hasKnownCodePrefix("UNKNOWN_ERROR"));

    try std.testing.expect(domainForCode(code.CORE_TIMEOUT) == .core);
    try std.testing.expect(domainForCode(code.LOGGING_WRITE_FAILED) == .logging);
}

test "known internal error names map to stable kinds" {
    try std.testing.expect(kindForErrorName("MethodNotFound") == .method_not_found);
    try std.testing.expect(kindForErrorName("Timeout") == .timeout);
    try std.testing.expect(kindForErrorName("UnknownField") == .validation_unknown_field);
    try std.testing.expect(kindForErrorName("NoteAlreadyExists") == .validation_note_already_exists);
    try std.testing.expect(kindForErrorName("NoteNotFound") == .validation_note_not_found);
    try std.testing.expect(kindForErrorName("AuthorityDenied") == .authority_denied);
    try std.testing.expect(kindForErrorName("NoSuchThing") == null);
}

test "helper constructors set stable defaults" {
    const internal_error = internal("panic while dispatching command");
    try std.testing.expectEqualStrings(code.CORE_INTERNAL_ERROR, internal_error.code);
    try std.testing.expect(!internal_error.retryable);

    const timeout_error = timeout("command exceeded timeout");
    try std.testing.expectEqualStrings(code.CORE_TIMEOUT, timeout_error.code);
    try std.testing.expect(timeout_error.retryable);

    const validation_error = validationFailed(
        "request validation failed",
        "{\"issues\":[{\"path\":\"gateway.port\"}]}",
    );
    try std.testing.expectEqualStrings(code.VALIDATION_FAILED, validation_error.code);
    try std.testing.expect(validation_error.details_json != null);
}

test "internal error mapping covers common framework failures" {
    const DispatchError = error{
        MethodNotFound,
        Timeout,
        UnknownField,
        NoteAlreadyExists,
        NoteNotFound,
        AuthorityDenied,
        PluginNotFound,
        WindowNotFound,
        InvalidMessage,
        UnexpectedFailure,
    };

    const method_error = fromInternalError(DispatchError.MethodNotFound, .{ .target = "config.set" });
    try std.testing.expectEqualStrings(code.CORE_METHOD_NOT_FOUND, method_error.code);
    try std.testing.expectEqualStrings("config.set", method_error.target.?);

    const timeout_error = fromInternalError(DispatchError.Timeout, .{ .message = "dispatcher timed out" });
    try std.testing.expectEqualStrings(code.CORE_TIMEOUT, timeout_error.code);
    try std.testing.expect(timeout_error.retryable);
    try std.testing.expectEqualStrings("dispatcher timed out", timeout_error.message);

    const validation_error = fromInternalError(DispatchError.UnknownField, .{
        .target = "gateway.port",
        .details_json = "{\"path\":\"gateway.port\"}",
    });
    try std.testing.expectEqualStrings(code.VALIDATION_UNKNOWN_FIELD, validation_error.code);
    try std.testing.expectEqualStrings("gateway.port", validation_error.target.?);

    const authority_error = fromInternalError(DispatchError.AuthorityDenied, .{
        .message = "bridge caller is not allowed",
        .target = "service.restart",
    });
    try std.testing.expectEqualStrings(code.AUTHORITY_DENIED, authority_error.code);
    try std.testing.expectEqualStrings("service.restart", authority_error.target.?);

    const note_error = fromInternalError(DispatchError.NoteNotFound, .{});
    try std.testing.expectEqualStrings(code.VALIDATION_NOTE_NOT_FOUND, note_error.code);
    try std.testing.expectEqualStrings("note document not found", note_error.message);

    const note_exists_error = fromInternalError(DispatchError.NoteAlreadyExists, .{});
    try std.testing.expectEqualStrings(code.VALIDATION_NOTE_ALREADY_EXISTS, note_exists_error.code);
    try std.testing.expectEqualStrings("note path already exists", note_exists_error.message);

    const plugin_error = fromInternalError(DispatchError.PluginNotFound, .{ .target = "fs" });
    try std.testing.expectEqualStrings(code.PLUGIN_NOT_FOUND, plugin_error.code);
    try std.testing.expectEqualStrings("fs", plugin_error.target.?);

    const window_error = fromInternalError(DispatchError.WindowNotFound, .{ .target = "main" });
    try std.testing.expectEqualStrings(code.WINDOW_NOT_FOUND, window_error.code);
    try std.testing.expectEqualStrings("main", window_error.target.?);

    const ipc_error = fromInternalError(DispatchError.InvalidMessage, .{});
    try std.testing.expectEqualStrings(code.IPC_INVALID_MESSAGE, ipc_error.code);

    const fallback_error = fromInternalError(DispatchError.UnexpectedFailure, .{});
    try std.testing.expectEqualStrings(code.CORE_INTERNAL_ERROR, fallback_error.code);
    try std.testing.expectEqualStrings("UnexpectedFailure", fallback_error.message);
}
