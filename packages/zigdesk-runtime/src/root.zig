const std = @import("std");

pub const MODULE_NAME = "runtime";

pub const ModuleStage = enum {
    contracts,
};

pub const MODULE_STAGE: ModuleStage = .contracts;

pub const content_source = @import("content_source.zig");
pub const events = @import("events.zig");
pub const bootstrap = @import("bootstrap.zig");
pub const webview = @import("webview.zig");
pub const window = @import("window.zig");
pub const runtime = @import("runtime.zig");

pub const ContentSourceKind = content_source.ContentSourceKind;
pub const ContentSource = content_source.ContentSource;
pub const RuntimeEventType = events.RuntimeEventType;
pub const RuntimeEvent = events.RuntimeEvent;
pub const RuntimeEventHandler = events.RuntimeEventHandler;
pub const RuntimeWebview = webview.RuntimeWebview;
pub const RuntimeWindow = window.RuntimeWindow;
pub const WindowConfig = window.WindowConfig;
pub const RuntimeConfig = runtime.RuntimeConfig;
pub const IpcMessageMeta = runtime.IpcMessageMeta;
pub const IpcMessage = runtime.IpcMessage;
pub const IpcHandler = runtime.IpcHandler;
pub const Runtime = runtime.Runtime;
pub const BootstrapMessageKind = bootstrap.BootstrapMessageKind;
pub const EventScope = bootstrap.EventScope;
pub const ChannelFrameKind = bootstrap.ChannelFrameKind;
pub const PayloadType = bootstrap.PayloadType;
pub const BootstrapErrorPayload = bootstrap.BootstrapErrorPayload;
pub const BootstrapInvokeRequest = bootstrap.BootstrapInvokeRequest;
pub const BootstrapEventRequest = bootstrap.BootstrapEventRequest;
pub const BootstrapCancelChannelRequest = bootstrap.BootstrapCancelChannelRequest;
pub const BootstrapResponseEnvelope = bootstrap.BootstrapResponseEnvelope;
pub const BootstrapEventEnvelope = bootstrap.BootstrapEventEnvelope;
pub const BootstrapChannelEnvelope = bootstrap.BootstrapChannelEnvelope;
pub const BootstrapContract = bootstrap.BootstrapContract;
pub const INTERNAL_BRIDGE_NAME = bootstrap.INTERNAL_BRIDGE_NAME;

test {
    std.testing.refAllDecls(@This());
}

test "runtime contracts exports are available" {
    try std.testing.expectEqualStrings("runtime", MODULE_NAME);
    try std.testing.expect(MODULE_STAGE == .contracts);
    try std.testing.expectEqualStrings("dev_server", ContentSourceKind.dev_server.asText());
    try std.testing.expectEqualStrings("runtime.started", RuntimeEventType.runtime_started.asText());
    try std.testing.expectEqualStrings("__ZIGDESK_INTERNAL__", INTERNAL_BRIDGE_NAME);
}
