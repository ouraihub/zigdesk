const std = @import("std");
const foundation = @import("zigdesk-foundation");
const model = @import("model.zig");

pub const Permission = model.Permission;
pub const ScopeKind = model.ScopeKind;
pub const CommandDescriptor = model.CommandDescriptor;
pub const ResolvedScope = model.ResolvedScope;
pub const ScopeResolution = model.ScopeResolution;
pub const ScopeRule = @import("zigdesk-codegen").ScopeRule;

pub const ScopeResolver = struct {
    pub fn resolve(
        allocator: std.mem.Allocator,
        permissions: []const Permission,
        command_descriptor: CommandDescriptor,
        payload_json: ?[]const u8,
    ) !ScopeResolution {
        var path_allow = std.ArrayListUnmanaged([]const u8).empty;
        var path_deny = std.ArrayListUnmanaged([]const u8).empty;
        var url_allow = std.ArrayListUnmanaged([]const u8).empty;
        var url_deny = std.ArrayListUnmanaged([]const u8).empty;
        var connection_allow = std.ArrayListUnmanaged([]const u8).empty;
        var connection_deny = std.ArrayListUnmanaged([]const u8).empty;
        var store_allow = std.ArrayListUnmanaged([]const u8).empty;
        var store_deny = std.ArrayListUnmanaged([]const u8).empty;

        errdefer path_allow.deinit(allocator);
        errdefer path_deny.deinit(allocator);
        errdefer url_allow.deinit(allocator);
        errdefer url_deny.deinit(allocator);
        errdefer connection_allow.deinit(allocator);
        errdefer connection_deny.deinit(allocator);
        errdefer store_allow.deinit(allocator);
        errdefer store_deny.deinit(allocator);

        var parsed_payload: ParsedPayload = .not_provided;
        defer parsed_payload.deinit();
        if (payload_json) |payload| {
            parsed_payload = blk: {
                const parsed = std.json.parseFromSlice(std.json.Value, allocator, payload, .{}) catch break :blk .invalid_json;
                break :blk ParsedPayload{ .parsed = parsed };
            };
        }

        for (command_descriptor.scoped_args) |scoped_arg| {
            const allow_count_before = allowCountForKind(
                scoped_arg.kind,
                &path_allow,
                &url_allow,
                &connection_allow,
                &store_allow,
            );

            for (permissions) |permission| {
                const maybe_rule = getScopeRule(permission, scoped_arg.kind);
                if (maybe_rule) |rule| {
                    try appendScopeRule(
                        allocator,
                        rule,
                        scoped_arg.kind,
                        &path_allow,
                        &path_deny,
                        &url_allow,
                        &url_deny,
                        &connection_allow,
                        &connection_deny,
                        &store_allow,
                        &store_deny,
                    );
                }
            }

            const allow_count_after = allowCountForKind(
                scoped_arg.kind,
                &path_allow,
                &url_allow,
                &connection_allow,
                &store_allow,
            );
            if (allow_count_after == allow_count_before) {
                return denyScopeResolution(
                    allocator,
                    &path_allow,
                    &path_deny,
                    &url_allow,
                    &url_deny,
                    &connection_allow,
                    &connection_deny,
                    &store_allow,
                    &store_deny,
                    foundation.ErrorCodes.AUTHORITY_SCOPE_DENIED,
                );
            }

            const payload_value = extractPayloadString(parsed_payload, scoped_arg.name) catch |err| {
                return denyScopeResolution(
                    allocator,
                    &path_allow,
                    &path_deny,
                    &url_allow,
                    &url_deny,
                    &connection_allow,
                    &connection_deny,
                    &store_allow,
                    &store_deny,
                    reasonForExtractError(err),
                );
            };

            if (!matchesResolvedScope(scoped_arg.kind, payload_value, &path_allow, &path_deny, &url_allow, &url_deny, &connection_allow, &connection_deny, &store_allow, &store_deny)) {
                return denyScopeResolution(
                    allocator,
                    &path_allow,
                    &path_deny,
                    &url_allow,
                    &url_deny,
                    &connection_allow,
                    &connection_deny,
                    &store_allow,
                    &store_deny,
                    foundation.ErrorCodes.AUTHORITY_SCOPE_DENIED,
                );
            }
        }

        return allowScopeResolution(
            allocator,
            &path_allow,
            &path_deny,
            &url_allow,
            &url_deny,
            &connection_allow,
            &connection_deny,
            &store_allow,
            &store_deny,
        );
    }
};

const ParsedPayload = union(enum) {
    not_provided,
    invalid_json,
    parsed: std.json.Parsed(std.json.Value),

    fn deinit(self: *ParsedPayload) void {
        switch (self.*) {
            .parsed => |*parsed| parsed.deinit(),
            else => {},
        }
    }
};

fn allowScopeResolution(
    allocator: std.mem.Allocator,
    path_allow: *std.ArrayListUnmanaged([]const u8),
    path_deny: *std.ArrayListUnmanaged([]const u8),
    url_allow: *std.ArrayListUnmanaged([]const u8),
    url_deny: *std.ArrayListUnmanaged([]const u8),
    connection_allow: *std.ArrayListUnmanaged([]const u8),
    connection_deny: *std.ArrayListUnmanaged([]const u8),
    store_allow: *std.ArrayListUnmanaged([]const u8),
    store_deny: *std.ArrayListUnmanaged([]const u8),
) !ScopeResolution {
    return .{
        .allocator = allocator,
        .allow = true,
        .resolved_scope = .{
            .path_allow = try path_allow.toOwnedSlice(allocator),
            .path_deny = try path_deny.toOwnedSlice(allocator),
            .url_allow = try url_allow.toOwnedSlice(allocator),
            .url_deny = try url_deny.toOwnedSlice(allocator),
            .connection_allow = try connection_allow.toOwnedSlice(allocator),
            .connection_deny = try connection_deny.toOwnedSlice(allocator),
            .store_name_allow = try store_allow.toOwnedSlice(allocator),
            .store_name_deny = try store_deny.toOwnedSlice(allocator),
        },
    };
}

fn denyScopeResolution(
    allocator: std.mem.Allocator,
    path_allow: *std.ArrayListUnmanaged([]const u8),
    path_deny: *std.ArrayListUnmanaged([]const u8),
    url_allow: *std.ArrayListUnmanaged([]const u8),
    url_deny: *std.ArrayListUnmanaged([]const u8),
    connection_allow: *std.ArrayListUnmanaged([]const u8),
    connection_deny: *std.ArrayListUnmanaged([]const u8),
    store_allow: *std.ArrayListUnmanaged([]const u8),
    store_deny: *std.ArrayListUnmanaged([]const u8),
    reason: []const u8,
) !ScopeResolution {
    return .{
        .allocator = allocator,
        .allow = false,
        .reason = reason,
        .resolved_scope = .{
            .path_allow = try path_allow.toOwnedSlice(allocator),
            .path_deny = try path_deny.toOwnedSlice(allocator),
            .url_allow = try url_allow.toOwnedSlice(allocator),
            .url_deny = try url_deny.toOwnedSlice(allocator),
            .connection_allow = try connection_allow.toOwnedSlice(allocator),
            .connection_deny = try connection_deny.toOwnedSlice(allocator),
            .store_name_allow = try store_allow.toOwnedSlice(allocator),
            .store_name_deny = try store_deny.toOwnedSlice(allocator),
        },
    };
}

fn extractPayloadString(parsed_payload: ParsedPayload, field_name: []const u8) ![]const u8 {
    return switch (parsed_payload) {
        .not_provided => error.MissingScopedArg,
        .invalid_json => error.InvalidPayloadJson,
        .parsed => |payload| blk: {
            if (payload.value != .object) break :blk error.InvalidPayloadJson;
            const value = payload.value.object.get(field_name) orelse break :blk error.MissingScopedArg;
            break :blk switch (value) {
                .string => |text| text,
                else => error.ScopedArgTypeMismatch,
            };
        },
    };
}

fn reasonForExtractError(err: anyerror) []const u8 {
    return switch (err) {
        error.InvalidPayloadJson => foundation.ErrorCodes.AUTHORITY_INVALID_PAYLOAD_JSON,
        error.MissingScopedArg => foundation.ErrorCodes.AUTHORITY_MISSING_SCOPED_ARG,
        error.ScopedArgTypeMismatch => foundation.ErrorCodes.AUTHORITY_SCOPED_ARG_TYPE_MISMATCH,
        else => foundation.ErrorCodes.AUTHORITY_SCOPE_DENIED,
    };
}

fn matchesResolvedScope(
    kind: ScopeKind,
    payload_value: []const u8,
    path_allow: *const std.ArrayListUnmanaged([]const u8),
    path_deny: *const std.ArrayListUnmanaged([]const u8),
    url_allow: *const std.ArrayListUnmanaged([]const u8),
    url_deny: *const std.ArrayListUnmanaged([]const u8),
    connection_allow: *const std.ArrayListUnmanaged([]const u8),
    connection_deny: *const std.ArrayListUnmanaged([]const u8),
    store_allow: *const std.ArrayListUnmanaged([]const u8),
    store_deny: *const std.ArrayListUnmanaged([]const u8),
) bool {
    return switch (kind) {
        .path => matchesPathScope(payload_value, path_allow.items, path_deny.items),
        .url => matchesUrlScope(payload_value, url_allow.items, url_deny.items),
        .connection => matchesExactScope(payload_value, connection_allow.items, connection_deny.items),
        .storeName => matchesExactScope(payload_value, store_allow.items, store_deny.items),
    };
}

fn matchesExactScope(value: []const u8, allow: []const []const u8, deny: []const []const u8) bool {
    for (deny) |entry| {
        if (std.mem.eql(u8, entry, value)) return false;
    }
    for (allow) |entry| {
        if (std.mem.eql(u8, entry, value)) return true;
    }
    return false;
}

fn matchesPathScope(value: []const u8, allow: []const []const u8, deny: []const []const u8) bool {
    for (deny) |entry| {
        if (pathPatternMatches(entry, value)) return false;
    }
    for (allow) |entry| {
        if (pathPatternMatches(entry, value)) return true;
    }
    return false;
}

fn pathPatternMatches(pattern: []const u8, value: []const u8) bool {
    var pattern_buffer: [1024]u8 = undefined;
    var value_buffer: [1024]u8 = undefined;
    const normalized_pattern = canonicalizePath(&pattern_buffer, pattern);
    const normalized_value = canonicalizePath(&value_buffer, value);

    if (std.mem.endsWith(u8, normalized_pattern, "/**")) {
        const prefix = normalized_pattern[0 .. normalized_pattern.len - 3];
        if (!std.mem.startsWith(u8, normalized_value, prefix)) return false;
        if (normalized_value.len == prefix.len) return true;
        return normalized_value[prefix.len] == '/';
    }

    return std.mem.eql(u8, normalized_pattern, normalized_value);
}

fn canonicalizePath(buffer: []u8, input: []const u8) []const u8 {
    var index: usize = 0;
    const windows_drive_style = input.len >= 2 and input[1] == ':';
    for (input) |ch| {
        if (index >= buffer.len) break;
        var normalized = if (ch == '\\') '/' else ch;
        if (windows_drive_style and std.ascii.isAlphabetic(normalized)) {
            normalized = std.ascii.toLower(normalized);
        }
        buffer[index] = normalized;
        index += 1;
    }

    var parts = std.mem.splitScalar(u8, buffer[0..index], '/');
    var out_index: usize = 0;
    var first = true;

    while (parts.next()) |part| {
        if (part.len == 0 or std.mem.eql(u8, part, ".")) continue;
        if (std.mem.eql(u8, part, "..")) {
            while (out_index > 0 and buffer[out_index - 1] != '/') {
                out_index -= 1;
            }
            if (out_index > 0) out_index -= 1;
            continue;
        }

        if (!first and out_index < buffer.len) {
            buffer[out_index] = '/';
            out_index += 1;
        }
        first = false;

        if (out_index + part.len > buffer.len) break;
        std.mem.copyForwards(u8, buffer[out_index .. out_index + part.len], part);
        out_index += part.len;
    }

    return buffer[0..out_index];
}

fn matchesUrlScope(value: []const u8, allow: []const []const u8, deny: []const []const u8) bool {
    for (deny) |entry| {
        if (urlPatternMatches(entry, value)) return false;
    }
    for (allow) |entry| {
        if (urlPatternMatches(entry, value)) return true;
    }
    return false;
}

fn urlPatternMatches(pattern: []const u8, value: []const u8) bool {
    const parsed_pattern = splitUrl(pattern) orelse return std.mem.eql(u8, pattern, value);
    const parsed_value = splitUrl(value) orelse return false;

    if (parsed_pattern.scheme.len > 0 and !std.mem.eql(u8, parsed_pattern.scheme, parsed_value.scheme)) return false;
    const pattern_port = parsed_pattern.port orelse defaultPortForScheme(parsed_pattern.scheme);
    const value_port = parsed_value.port orelse defaultPortForScheme(parsed_value.scheme);
    if (pattern_port) |expected_port| {
        const actual_port = value_port orelse return false;
        if (!std.mem.eql(u8, expected_port, actual_port)) return false;
    }

    const pattern_host = parsed_pattern.host;
    const value_host = parsed_value.host;

    if (std.mem.startsWith(u8, pattern_host, "*.")) {
        const suffix = pattern_host[1..];
        if (!asciiEndsWithIgnoreCase(value_host, suffix)) return false;
        return value_host.len > suffix.len;
    }

    return std.ascii.eqlIgnoreCase(pattern_host, value_host);
}

fn splitUrl(url: []const u8) ?struct { scheme: []const u8, host: []const u8, port: ?[]const u8 } {
    const scheme_sep = std.mem.indexOf(u8, url, "://") orelse return null;
    const scheme = url[0..scheme_sep];
    const rest = url[scheme_sep + 3 ..];
    if (rest.len == 0) return null;

    const authority_end = firstUrlAuthorityDelimiter(rest);
    const authority = rest[0..authority_end];
    if (authority.len == 0) return null;

    const colon_index = std.mem.lastIndexOfScalar(u8, authority, ':');
    const host = if (colon_index) |index| authority[0..index] else authority;
    const port = if (colon_index) |index| authority[index + 1 ..] else null;
    if (host.len == 0) return null;

    return .{ .scheme = scheme, .host = host, .port = port };
}

fn defaultPortForScheme(scheme: []const u8) ?[]const u8 {
    if (std.ascii.eqlIgnoreCase(scheme, "https")) return "443";
    if (std.ascii.eqlIgnoreCase(scheme, "http")) return "80";
    return null;
}

fn asciiEndsWithIgnoreCase(haystack: []const u8, suffix: []const u8) bool {
    if (suffix.len > haystack.len) return false;
    return std.ascii.eqlIgnoreCase(haystack[haystack.len - suffix.len ..], suffix);
}

fn firstUrlAuthorityDelimiter(rest: []const u8) usize {
    var end = rest.len;
    if (std.mem.indexOfScalar(u8, rest, '/')) |index| end = @min(end, index);
    if (std.mem.indexOfScalar(u8, rest, '?')) |index| end = @min(end, index);
    if (std.mem.indexOfScalar(u8, rest, '#')) |index| end = @min(end, index);
    return end;
}

fn getScopeRule(permission: Permission, kind: ScopeKind) ?ScopeRule {
    return switch (kind) {
        .path => permission.scopes.path,
        .url => permission.scopes.url,
        .connection => permission.scopes.connection,
        .storeName => permission.scopes.storeName,
    };
}

fn appendScopeRule(
    allocator: std.mem.Allocator,
    rule: ScopeRule,
    kind: ScopeKind,
    path_allow: *std.ArrayListUnmanaged([]const u8),
    path_deny: *std.ArrayListUnmanaged([]const u8),
    url_allow: *std.ArrayListUnmanaged([]const u8),
    url_deny: *std.ArrayListUnmanaged([]const u8),
    connection_allow: *std.ArrayListUnmanaged([]const u8),
    connection_deny: *std.ArrayListUnmanaged([]const u8),
    store_allow: *std.ArrayListUnmanaged([]const u8),
    store_deny: *std.ArrayListUnmanaged([]const u8),
) !void {
    const allow_target, const deny_target = switch (kind) {
        .path => .{ path_allow, path_deny },
        .url => .{ url_allow, url_deny },
        .connection => .{ connection_allow, connection_deny },
        .storeName => .{ store_allow, store_deny },
    };

    for (rule.allow) |value| try appendUniqueString(allow_target, allocator, value);
    for (rule.deny) |value| try appendUniqueString(deny_target, allocator, value);
}

fn allowCountForKind(
    kind: ScopeKind,
    path_allow: *const std.ArrayListUnmanaged([]const u8),
    url_allow: *const std.ArrayListUnmanaged([]const u8),
    connection_allow: *const std.ArrayListUnmanaged([]const u8),
    store_allow: *const std.ArrayListUnmanaged([]const u8),
) usize {
    return switch (kind) {
        .path => path_allow.items.len,
        .url => url_allow.items.len,
        .connection => connection_allow.items.len,
        .storeName => store_allow.items.len,
    };
}

fn appendUniqueString(list: *std.ArrayListUnmanaged([]const u8), allocator: std.mem.Allocator, value: []const u8) !void {
    for (list.items) |existing| {
        if (std.mem.eql(u8, existing, value)) return;
    }
    try list.append(allocator, value);
}

test "scope resolver merges allow and deny path rules" {
    const permissions = [_]Permission{
        .{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{
                .path = .{ .allow = &.{"$WORKSPACE/**"}, .deny = &.{"$WORKSPACE/.secret/**"} },
            },
        },
        .{
            .identifier = "fs.readAppData",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{
                .path = .{ .allow = &.{"$APPDATA/**"}, .deny = &.{} },
            },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "fs.readTextFile",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"path\":\"$WORKSPACE/file.md\"}");
    defer resolution.deinit();

    try std.testing.expect(resolution.allow);
    try std.testing.expectEqual(@as(usize, 2), resolution.resolved_scope.path_allow.len);
    try std.testing.expectEqual(@as(usize, 1), resolution.resolved_scope.path_deny.len);
}

test "scope resolver denies when required allow scope is missing" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{
                .url = .{ .allow = &.{}, .deny = &.{"https://evil.example.com"} },
            },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://safe.example.com\"}");
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_SCOPE_DENIED, resolution.reason.?);
}

test "scope resolver supports connection and store scopes" {
    const permissions = [_]Permission{
        .{
            .identifier = "sql.default",
            .commands = .{ .allow = &.{"sql.query"} },
            .scopes = .{
                .connection = .{ .allow = &.{"sqlite:app.db"}, .deny = &.{} },
                .storeName = .{ .allow = &.{"settings"}, .deny = &.{"secrets"} },
            },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "sql.query",
        .scoped_args = &.{
            .{ .name = "connection", .kind = .connection },
            .{ .name = "storeName", .kind = .storeName },
        },
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"connection\":\"sqlite:app.db\",\"storeName\":\"settings\"}");
    defer resolution.deinit();

    try std.testing.expect(resolution.allow);
    try std.testing.expectEqualStrings("sqlite:app.db", resolution.resolved_scope.connection_allow[0]);
    try std.testing.expectEqualStrings("settings", resolution.resolved_scope.store_name_allow[0]);
    try std.testing.expectEqualStrings("secrets", resolution.resolved_scope.store_name_deny[0]);
}

test "scope resolver denies path when payload misses allow rule" {
    const permissions = [_]Permission{
        .{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{ .path = .{ .allow = &.{"C:/workspace/**"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "fs.readTextFile",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"path\":\"C:/other/file.md\"}");
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
}

test "scope resolver path matching respects directory boundaries and dot segments" {
    const permissions = [_]Permission{
        .{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{ .path = .{ .allow = &.{"C:/workspace/**"}, .deny = &.{"C:/workspace/private/**"} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "fs.readTextFile",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    };

    var ok_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"path\":\"C:\\\\workspace\\\\notes\\\\..\\\\note.md\"}");
    defer ok_resolution.deinit();
    try std.testing.expect(ok_resolution.allow);

    var boundary_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"path\":\"C:/workspace-other/file.md\"}");
    defer boundary_resolution.deinit();
    try std.testing.expect(!boundary_resolution.allow);

    var denied_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"path\":\"C:/workspace/private/secret.md\"}");
    defer denied_resolution.deinit();
    try std.testing.expect(!denied_resolution.allow);
}

test "scope resolver supports wildcard host matching for urls" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{ .url = .{ .allow = &.{"https://*.example.com"}, .deny = &.{"https://blocked.example.com"} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var allow_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://api.example.com\"}");
    defer allow_resolution.deinit();
    try std.testing.expect(allow_resolution.allow);

    var deny_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://blocked.example.com\"}");
    defer deny_resolution.deinit();
    try std.testing.expect(!deny_resolution.allow);
}

test "scope resolver url matching respects explicit ports" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{ .url = .{ .allow = &.{"https://api.example.com:8443"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var ok_resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://api.example.com:8443/path\"}");
    defer ok_resolution.deinit();
    try std.testing.expect(ok_resolution.allow);

    var wrong_port = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://api.example.com:9443/path\"}");
    defer wrong_port.deinit();
    try std.testing.expect(!wrong_port.allow);
}

test "scope resolver url matching tolerates default https port and query fragments" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{ .url = .{ .allow = &.{"https://API.EXAMPLE.com"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":\"https://api.example.com:443/path?q=1#frag\"}");
    defer resolution.deinit();
    try std.testing.expect(resolution.allow);
}

test "scope resolver returns specific reason when payload field is missing" {
    const permissions = [_]Permission{
        .{
            .identifier = "fs.readWorkspace",
            .commands = .{ .allow = &.{"fs.readTextFile"} },
            .scopes = .{ .path = .{ .allow = &.{"C:/workspace/**"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "fs.readTextFile",
        .scoped_args = &.{.{ .name = "path", .kind = .path }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"other\":\"C:/workspace/file.md\"}");
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_MISSING_SCOPED_ARG, resolution.reason.?);
}

test "scope resolver returns specific reason when payload field type mismatches" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{ .url = .{ .allow = &.{"https://api.example.com"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{\"url\":123}");
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_SCOPED_ARG_TYPE_MISMATCH, resolution.reason.?);
}

test "scope resolver returns specific reason when payload json is invalid" {
    const permissions = [_]Permission{
        .{
            .identifier = "http.default",
            .commands = .{ .allow = &.{"http.request"} },
            .scopes = .{ .url = .{ .allow = &.{"https://api.example.com"}, .deny = &.{} } },
        },
    };
    const descriptor = CommandDescriptor{
        .name = "http.request",
        .scoped_args = &.{.{ .name = "url", .kind = .url }},
    };

    var resolution = try ScopeResolver.resolve(std.testing.allocator, permissions[0..], descriptor, "{");
    defer resolution.deinit();

    try std.testing.expect(!resolution.allow);
    try std.testing.expectEqualStrings(foundation.ErrorCodes.AUTHORITY_INVALID_PAYLOAD_JSON, resolution.reason.?);
}
