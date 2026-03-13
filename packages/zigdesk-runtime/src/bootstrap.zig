const std = @import("std");

pub const INTERNAL_BRIDGE_NAME = "__ZIGDESK_INTERNAL__";

pub const BootstrapMessageKind = enum {
    invoke,
    event,
    cancel_channel,
    response,
    channel,

    pub fn asText(self: BootstrapMessageKind) []const u8 {
        return switch (self) {
            .invoke => "invoke",
            .event => "event",
            .cancel_channel => "cancel_channel",
            .response => "response",
            .channel => "channel",
        };
    }
};

pub const EventScope = enum {
    global,
    window,
    internal,

    pub fn asText(self: EventScope) []const u8 {
        return switch (self) {
            .global => "global",
            .window => "window",
            .internal => "internal",
        };
    }
};

pub const ChannelFrameKind = enum {
    data,
    @"error",
    end,

    pub fn asText(self: ChannelFrameKind) []const u8 {
        return switch (self) {
            .data => "data",
            .@"error" => "error",
            .end => "end",
        };
    }
};

pub const PayloadType = enum {
    json,
    bytes,

    pub fn asText(self: PayloadType) []const u8 {
        return switch (self) {
            .json => "json",
            .bytes => "bytes",
        };
    }
};

pub const BootstrapErrorPayload = struct {
    code: []const u8,
    message: []const u8,
    retryable: ?bool = null,
    details_json: ?[]const u8 = null,

    pub fn writeJson(self: BootstrapErrorPayload, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "code", self.code);
        try writeStringField(writer, &first, "message", self.message);
        if (self.retryable) |retryable| {
            try writeBoolField(writer, &first, "retryable", retryable);
        }
        if (self.details_json) |details_json| {
            try writeStringField(writer, &first, "details_json", details_json);
        }
        try writer.writeByte('}');
    }
};

pub const BootstrapInvokeRequest = struct {
    id: []const u8,
    kind: BootstrapMessageKind = .invoke,
    command: []const u8,
    payload_json: ?[]const u8 = null,

    pub fn writeJson(self: BootstrapInvokeRequest, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "id", self.id);
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeStringField(writer, &first, "command", self.command);
        if (self.payload_json) |payload_json| {
            try writeStringField(writer, &first, "payload_json", payload_json);
        }
        try writer.writeByte('}');
    }

    pub fn toJsonAlloc(self: BootstrapInvokeRequest, allocator: std.mem.Allocator) ![]u8 {
        var buffer: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buffer.deinit(allocator);
        try self.writeJson(buffer.writer(allocator));
        return buffer.toOwnedSlice(allocator);
    }
};

pub const BootstrapEventRequest = struct {
    kind: BootstrapMessageKind = .event,
    name: []const u8,
    scope: EventScope = .global,
    target_window_label: ?[]const u8 = null,
    payload_json: ?[]const u8 = null,

    pub fn writeJson(self: BootstrapEventRequest, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeStringField(writer, &first, "name", self.name);
        try writeStringField(writer, &first, "scope", self.scope.asText());
        if (self.target_window_label) |target_window_label| {
            try writeStringField(writer, &first, "target_window_label", target_window_label);
        }
        if (self.payload_json) |payload_json| {
            try writeStringField(writer, &first, "payload_json", payload_json);
        }
        try writer.writeByte('}');
    }
};

pub const BootstrapCancelChannelRequest = struct {
    kind: BootstrapMessageKind = .cancel_channel,
    channel_id: []const u8,

    pub fn writeJson(self: BootstrapCancelChannelRequest, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeStringField(writer, &first, "channel_id", self.channel_id);
        try writer.writeByte('}');
    }
};

pub const BootstrapResponseEnvelope = struct {
    id: []const u8,
    kind: BootstrapMessageKind = .response,
    ok: bool,
    data_json: ?[]const u8 = null,
    @"error": ?BootstrapErrorPayload = null,

    pub fn writeJson(self: BootstrapResponseEnvelope, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "id", self.id);
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeBoolField(writer, &first, "ok", self.ok);
        if (self.data_json) |data_json| {
            try writeStringField(writer, &first, "data_json", data_json);
        }
        if (self.@"error") |app_error| {
            try beginObjectField(writer, &first, "error");
            try app_error.writeJson(writer);
        }
        try writer.writeByte('}');
    }

    pub fn toJsonAlloc(self: BootstrapResponseEnvelope, allocator: std.mem.Allocator) ![]u8 {
        var buffer: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buffer.deinit(allocator);
        try self.writeJson(buffer.writer(allocator));
        return buffer.toOwnedSlice(allocator);
    }
};

pub const BootstrapEventEnvelope = struct {
    kind: BootstrapMessageKind = .event,
    name: []const u8,
    scope: EventScope = .global,
    target_window_label: ?[]const u8 = null,
    payload_json: ?[]const u8 = null,

    pub fn writeJson(self: BootstrapEventEnvelope, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeStringField(writer, &first, "name", self.name);
        try writeStringField(writer, &first, "scope", self.scope.asText());
        if (self.target_window_label) |target_window_label| {
            try writeStringField(writer, &first, "target_window_label", target_window_label);
        }
        if (self.payload_json) |payload_json| {
            try writeStringField(writer, &first, "payload_json", payload_json);
        }
        try writer.writeByte('}');
    }

    pub fn toJsonAlloc(self: BootstrapEventEnvelope, allocator: std.mem.Allocator) ![]u8 {
        var buffer: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buffer.deinit(allocator);
        try self.writeJson(buffer.writer(allocator));
        return buffer.toOwnedSlice(allocator);
    }
};

pub const BootstrapChannelEnvelope = struct {
    kind: BootstrapMessageKind = .channel,
    channel_id: []const u8,
    sequence: u64,
    frame_kind: ChannelFrameKind,
    payload_type: PayloadType = .json,
    payload_json: ?[]const u8 = null,
    @"error": ?BootstrapErrorPayload = null,

    pub fn writeJson(self: BootstrapChannelEnvelope, writer: anytype) !void {
        try writer.writeByte('{');
        var first = true;
        try writeStringField(writer, &first, "kind", self.kind.asText());
        try writeStringField(writer, &first, "channel_id", self.channel_id);
        try writeNumberField(writer, &first, "sequence", self.sequence);
        try writeStringField(writer, &first, "frame_kind", self.frame_kind.asText());
        try writeStringField(writer, &first, "payload_type", self.payload_type.asText());
        if (self.payload_json) |payload_json| {
            try writeStringField(writer, &first, "payload_json", payload_json);
        }
        if (self.@"error") |app_error| {
            try beginObjectField(writer, &first, "error");
            try app_error.writeJson(writer);
        }
        try writer.writeByte('}');
    }

    pub fn toJsonAlloc(self: BootstrapChannelEnvelope, allocator: std.mem.Allocator) ![]u8 {
        var buffer: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buffer.deinit(allocator);
        try self.writeJson(buffer.writer(allocator));
        return buffer.toOwnedSlice(allocator);
    }
};

pub const BootstrapContract = struct {
    bridge_name: []const u8 = INTERNAL_BRIDGE_NAME,
    invoke_method: []const u8 = "invoke",
    emit_method: []const u8 = "emit",
    listen_method: []const u8 = "listen",
    cancel_channel_method: []const u8 = "cancelChannel",
};

fn beginObjectField(writer: anytype, first: *bool, key: []const u8) !void {
    if (!first.*) {
        try writer.writeByte(',');
    }
    first.* = false;
    try writeJsonString(writer, key);
    try writer.writeByte(':');
}

fn writeStringField(writer: anytype, first: *bool, key: []const u8, value: []const u8) !void {
    try beginObjectField(writer, first, key);
    try writeJsonString(writer, value);
}

fn writeBoolField(writer: anytype, first: *bool, key: []const u8, value: bool) !void {
    try beginObjectField(writer, first, key);
    try writer.writeAll(if (value) "true" else "false");
}

fn writeNumberField(writer: anytype, first: *bool, key: []const u8, value: anytype) !void {
    try beginObjectField(writer, first, key);
    try writer.print("{}", .{value});
}

fn writeJsonString(writer: anytype, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |ch| {
        switch (ch) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => {
                if (ch < 32) {
                    try writer.print("\\u00{x:0>2}", .{ch});
                } else {
                    try writer.writeByte(ch);
                }
            },
        }
    }
    try writer.writeByte('"');
}

test "bootstrap contract stays stable" {
    const contract = BootstrapContract{};
    try std.testing.expectEqualStrings("__ZIGDESK_INTERNAL__", contract.bridge_name);
    try std.testing.expectEqualStrings("invoke", contract.invoke_method);
    try std.testing.expectEqualStrings("cancelChannel", contract.cancel_channel_method);
}

test "bootstrap message model uses stable string enums" {
    try std.testing.expectEqualStrings("invoke", BootstrapMessageKind.invoke.asText());
    try std.testing.expectEqualStrings("window", EventScope.window.asText());
    try std.testing.expectEqualStrings("end", ChannelFrameKind.end.asText());
    try std.testing.expectEqualStrings("json", PayloadType.json.asText());
}

test "bootstrap invoke and response payloads serialize with expected defaults" {
    const invoke_request = BootstrapInvokeRequest{
        .id = "req_01",
        .command = "app.getMetadata",
        .payload_json = "{}",
    };
    const response = BootstrapResponseEnvelope{
        .id = "req_01",
        .ok = true,
        .data_json = "{\"pong\":true}",
    };

    const invoke_json = try invoke_request.toJsonAlloc(std.testing.allocator);
    defer std.testing.allocator.free(invoke_json);

    const response_json = try response.toJsonAlloc(std.testing.allocator);
    defer std.testing.allocator.free(response_json);

    try std.testing.expect(std.mem.indexOf(u8, invoke_json, "\"kind\":\"invoke\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, response_json, "\"kind\":\"response\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, response_json, "\"ok\":true") != null);
}
