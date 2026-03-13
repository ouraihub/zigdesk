const std = @import("std");
const foundation = @import("zigdesk-foundation");
const manifest_model = @import("manifest.zig");

pub const Platform = manifest_model.Platform;
pub const ValidationIssue = foundation.ValidationIssue;
pub const ValidationReport = foundation.ValidationReport;
pub const ValidationSeverity = foundation.ValidationSeverity;
pub const AppError = foundation.AppError;

pub const ScopeRule = struct {
    allow: []const []const u8 = &.{},
    deny: []const []const u8 = &.{},
};

pub const PermissionCommands = struct {
    allow: []const []const u8 = &.{},
};

pub const PermissionScopes = struct {
    path: ?ScopeRule = null,
    url: ?ScopeRule = null,
    connection: ?ScopeRule = null,
    storeName: ?ScopeRule = null,
};

pub const Permission = struct {
    identifier: []const u8,
    description: ?[]const u8 = null,
    commands: PermissionCommands,
    scopes: PermissionScopes = .{},
};

pub const Capability = struct {
    identifier: []const u8,
    windows: []const []const u8 = &.{},
    platforms: []const Platform = &.{},
    origins: []const []const u8 = &.{},
    permissions: []const []const u8 = &.{},
};

pub const ParsedCapability = std.json.Parsed(Capability);
pub const ParsedPermission = std.json.Parsed(Permission);

pub const LoadedCapabilities = struct {
    allocator: std.mem.Allocator,
    sources: std.ArrayListUnmanaged([]u8) = .empty,
    parsed_items: std.ArrayListUnmanaged(ParsedCapability) = .empty,
    items: std.ArrayListUnmanaged(Capability) = .empty,
    validation: ValidationReport,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .validation = ValidationReport.init(allocator),
        };
    }

    pub fn deinit(self: *Self) void {
        for (self.parsed_items.items) |*parsed| {
            parsed.deinit();
        }
        for (self.sources.items) |source| {
            self.allocator.free(source);
        }
        self.sources.deinit(self.allocator);
        self.parsed_items.deinit(self.allocator);
        self.items.deinit(self.allocator);
        self.validation.deinit();
    }

    pub fn count(self: *const Self) usize {
        return self.items.items.len;
    }

    pub fn slice(self: *const Self) []const Capability {
        return self.items.items;
    }

    pub fn toAppError(self: *const Self, message: []const u8) AppError {
        if (self.validation.primaryIssue()) |issue| {
            return foundation.ErrorMapping.validationFailed(message, null).withTarget(issue.path);
        }
        return foundation.ErrorMapping.validationFailed(message, null);
    }
};

pub const LoadedPermissions = struct {
    allocator: std.mem.Allocator,
    sources: std.ArrayListUnmanaged([]u8) = .empty,
    parsed_items: std.ArrayListUnmanaged(ParsedPermission) = .empty,
    items: std.ArrayListUnmanaged(Permission) = .empty,
    validation: ValidationReport,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .validation = ValidationReport.init(allocator),
        };
    }

    pub fn deinit(self: *Self) void {
        for (self.parsed_items.items) |*parsed| {
            parsed.deinit();
        }
        for (self.sources.items) |source| {
            self.allocator.free(source);
        }
        self.sources.deinit(self.allocator);
        self.parsed_items.deinit(self.allocator);
        self.items.deinit(self.allocator);
        self.validation.deinit();
    }

    pub fn count(self: *const Self) usize {
        return self.items.items.len;
    }

    pub fn slice(self: *const Self) []const Permission {
        return self.items.items;
    }

    pub fn toAppError(self: *const Self, message: []const u8) AppError {
        if (self.validation.primaryIssue()) |issue| {
            return foundation.ErrorMapping.validationFailed(message, null).withTarget(issue.path);
        }
        return foundation.ErrorMapping.validationFailed(message, null);
    }
};

pub fn parseCapability(allocator: std.mem.Allocator, source: []const u8) !ParsedCapability {
    return std.json.parseFromSlice(Capability, allocator, source, .{});
}

pub fn parsePermission(allocator: std.mem.Allocator, source: []const u8) !ParsedPermission {
    return std.json.parseFromSlice(Permission, allocator, source, .{});
}

pub fn loadCapabilitiesFromDir(allocator: std.mem.Allocator, dir_path: []const u8) !LoadedCapabilities {
    var loaded = LoadedCapabilities.init(allocator);
    errdefer loaded.deinit();

    var dir = try openDirForPath(dir_path);
    defer dir.close();

    var iterator = dir.iterate();
    while (try iterator.next()) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.name, ".json")) continue;

        const source = try dir.readFileAlloc(allocator, entry.name, max_file_bytes);

        const parsed = parseCapability(allocator, source) catch |err| {
            defer allocator.free(source);
            const message = try std.fmt.allocPrint(allocator, "capability parse failed: {s}", .{@errorName(err)});
            defer allocator.free(message);
            try loaded.validation.add(
                entry.name,
                "INVALID_CAPABILITY_JSON",
                message,
                .@"error",
            );
            continue;
        };

        try loaded.sources.append(allocator, source);
        try loaded.parsed_items.append(allocator, parsed);
        try loaded.items.append(allocator, parsed.value);
    }

    try validateCapabilities(&loaded.validation, loaded.items.items);
    return loaded;
}

pub fn loadPermissionsFromDir(allocator: std.mem.Allocator, dir_path: []const u8) !LoadedPermissions {
    var loaded = LoadedPermissions.init(allocator);
    errdefer loaded.deinit();

    var dir = try openDirForPath(dir_path);
    defer dir.close();

    var iterator = dir.iterate();
    while (try iterator.next()) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.name, ".json")) continue;

        const source = try dir.readFileAlloc(allocator, entry.name, max_file_bytes);

        const parsed = parsePermission(allocator, source) catch |err| {
            defer allocator.free(source);
            const message = try std.fmt.allocPrint(allocator, "permission parse failed: {s}", .{@errorName(err)});
            defer allocator.free(message);
            try loaded.validation.add(
                entry.name,
                "INVALID_PERMISSION_JSON",
                message,
                .@"error",
            );
            continue;
        };

        try loaded.sources.append(allocator, source);
        try loaded.parsed_items.append(allocator, parsed);
        try loaded.items.append(allocator, parsed.value);
    }

    try validatePermissions(&loaded.validation, loaded.items.items);
    return loaded;
}

fn openDirForPath(dir_path: []const u8) !std.fs.Dir {
    if (std.fs.path.isAbsolute(dir_path)) {
        return std.fs.openDirAbsolute(dir_path, .{ .iterate = true });
    }

    return std.fs.cwd().openDir(dir_path, .{ .iterate = true });
}

fn validateCapabilities(report: *ValidationReport, capabilities: []const Capability) !void {
    for (capabilities, 0..) |capability, index| {
        if (capability.identifier.len == 0) {
            try report.add(
                "capabilities[]",
                "EMPTY_IDENTIFIER",
                "capability identifier must not be empty",
                .@"error",
            );
        }
        if (capability.windows.len == 0) {
            try report.add(
                capability.identifier,
                "EMPTY_WINDOW_SET",
                "capability must bind to at least one window",
                .@"error",
            );
        }
        if (capability.permissions.len == 0) {
            try report.add(
                capability.identifier,
                "EMPTY_PERMISSION_SET",
                "capability must reference at least one permission",
                .@"error",
            );
        }

        var other_index = index + 1;
        while (other_index < capabilities.len) : (other_index += 1) {
            if (std.mem.eql(u8, capability.identifier, capabilities[other_index].identifier)) {
                try report.add(
                    capability.identifier,
                    "DUPLICATE_IDENTIFIER",
                    "capability identifier must be unique",
                    .@"error",
                );
            }
        }
    }
}

fn validatePermissions(report: *ValidationReport, permissions: []const Permission) !void {
    for (permissions, 0..) |permission, index| {
        if (permission.identifier.len == 0) {
            try report.add(
                "permissions[]",
                "EMPTY_IDENTIFIER",
                "permission identifier must not be empty",
                .@"error",
            );
        }
        if (permission.commands.allow.len == 0) {
            try report.add(
                permission.identifier,
                "EMPTY_ALLOW_SET",
                "permission must allow at least one command",
                .@"error",
            );
        }

        try validateScopeRule(report, permission.identifier, "path", permission.scopes.path);
        try validateScopeRule(report, permission.identifier, "url", permission.scopes.url);
        try validateScopeRule(report, permission.identifier, "connection", permission.scopes.connection);
        try validateScopeRule(report, permission.identifier, "storeName", permission.scopes.storeName);

        var other_index = index + 1;
        while (other_index < permissions.len) : (other_index += 1) {
            if (std.mem.eql(u8, permission.identifier, permissions[other_index].identifier)) {
                try report.add(
                    permission.identifier,
                    "DUPLICATE_IDENTIFIER",
                    "permission identifier must be unique",
                    .@"error",
                );
            }
        }
    }
}

fn validateScopeRule(report: *ValidationReport, identifier: []const u8, scope_name: []const u8, rule: ?ScopeRule) !void {
    if (rule) |scope_rule| {
        if (scope_rule.allow.len == 0 and scope_rule.deny.len == 0) {
            const path = try std.fmt.allocPrint(report.allocator, "{s}.scopes.{s}", .{ identifier, scope_name });
            defer report.allocator.free(path);
            try report.add(
                path,
                "EMPTY_SCOPE_RULE",
                "scope rule must declare allow or deny entries",
                .@"error",
            );
        }
    }
}

const max_file_bytes: usize = 256 * 1024;

test "capability loader parses directory and validates duplicate identifiers" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(.{
        .sub_path = "main.json",
        .data =
        \\{
        \\  "identifier": "main-desktop",
        \\  "windows": ["main"],
        \\  "platforms": ["windows", "macos", "linux"],
        \\  "origins": ["app://local"],
        \\  "permissions": ["app.default", "window.default"]
        \\}
        ,
    });

    try tmp_dir.dir.writeFile(.{
        .sub_path = "duplicate.json",
        .data =
        \\{
        \\  "identifier": "main-desktop",
        \\  "windows": ["settings"],
        \\  "permissions": ["event.default"]
        \\}
        ,
    });

    const path = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(path);

    var loaded = try loadCapabilitiesFromDir(std.testing.allocator, path);
    defer loaded.deinit();

    try std.testing.expectEqual(@as(usize, 2), loaded.count());
    try std.testing.expect(loaded.validation.hasErrors());
    try std.testing.expectEqualStrings("DUPLICATE_IDENTIFIER", loaded.validation.primaryIssue().?.code);
}

test "permission loader parses directory and reports invalid scope rules" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(.{
        .sub_path = "fs.readWorkspace.json",
        .data =
        \\{
        \\  "identifier": "fs.readWorkspace",
        \\  "description": "allow reading workspace",
        \\  "commands": {
        \\    "allow": ["fs.readTextFile", "fs.readDir"]
        \\  },
        \\  "scopes": {
        \\    "path": {
        \\      "allow": ["$WORKSPACE/**"],
        \\      "deny": ["$WORKSPACE/.secret/**"]
        \\    }
        \\  }
        \\}
        ,
    });

    try tmp_dir.dir.writeFile(.{
        .sub_path = "invalid.json",
        .data =
        \\{
        \\  "identifier": "http.default",
        \\  "commands": {
        \\    "allow": []
        \\  },
        \\  "scopes": {
        \\    "url": {
        \\      "allow": [],
        \\      "deny": []
        \\    }
        \\  }
        \\}
        ,
    });

    const path = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(path);

    var loaded = try loadPermissionsFromDir(std.testing.allocator, path);
    defer loaded.deinit();

    try std.testing.expectEqual(@as(usize, 2), loaded.count());
    try std.testing.expect(loaded.validation.hasErrors());
    try std.testing.expect(loaded.validation.issueCount() >= 2);
}

test "invalid capability json becomes structured validation issue" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(.{
        .sub_path = "broken.json",
        .data = "{\"identifier\":123}",
    });

    const path = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(path);

    var loaded = try loadCapabilitiesFromDir(std.testing.allocator, path);
    defer loaded.deinit();

    try std.testing.expect(loaded.validation.hasErrors());
    try std.testing.expectEqualStrings("INVALID_CAPABILITY_JSON", loaded.validation.primaryIssue().?.code);
}
