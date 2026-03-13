const std = @import("std");
const core = @import("zigdesk-core");

const commands = @import("../commands/root.zig");
const workspace = @import("../workspace/root.zig");

pub const MODULE_NAME = "notes";

pub const CommandNames = struct {
    pub const list = "notes.list";
    pub const read = "notes.read";
    pub const create = "notes.create";
    pub const save = "notes.save";
    pub const rename = "notes.rename";
    pub const delete = "notes.delete";
};

const command_specs = [_]commands.CommandSpec{
    .{ .name = CommandNames.list, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.read, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.create, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.save, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.rename, .owner_module = MODULE_NAME },
    .{ .name = CommandNames.delete, .owner_module = MODULE_NAME },
};

pub const CreateNoteRequest = struct {
    title: ?[]const u8 = null,
    path: ?[]const u8 = null,
};

pub const NoteSummary = struct {
    id: []u8,
    path: []u8,
    title: []u8,
    updated_at: i128,
    tags: std.ArrayListUnmanaged([]u8) = .empty,
    excerpt: []u8,

    const Self = @This();

    pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        allocator.free(self.path);
        allocator.free(self.title);
        allocator.free(self.excerpt);
        for (self.tags.items) |tag| allocator.free(tag);
        self.tags.deinit(allocator);
    }
};

pub const ReadNoteRequest = struct {
    path: []const u8,
};

pub const SaveNoteRequest = struct {
    path: []const u8,
    body: []const u8,
};

pub const RenameNoteRequest = struct {
    path: []const u8,
    nextPath: []const u8,
};

pub const DeleteNoteRequest = struct {
    path: []const u8,
};

pub const NoteDocument = struct {
    id: []u8,
    path: []u8,
    title: []u8,
    body: []u8,
    frontmatter_json: []u8,
    updated_at: i128,

    const Self = @This();

    pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        allocator.free(self.path);
        allocator.free(self.title);
        allocator.free(self.body);
        allocator.free(self.frontmatter_json);
    }
};

const PreparedCreateRequest = struct {
    path: []u8,
    title: []u8,

    fn deinit(self: *const @This(), allocator: std.mem.Allocator) void {
        allocator.free(self.path);
        allocator.free(self.title);
    }
};

pub const Module = struct {
    allocator: std.mem.Allocator,
    workspace_module: ?*workspace.Module,

    pub fn init(allocator: std.mem.Allocator) Module {
        return .{ .allocator = allocator, .workspace_module = null };
    }

    pub fn deinit(self: *Module) void {
        _ = self;
    }

    pub fn commandSource(self: *const Module) commands.CommandSource {
        _ = self;
        return .{ .module_name = MODULE_NAME, .command_specs = &command_specs };
    }

    pub fn registerCommands(self: *Module, builder: *core.AppBuilder) !void {
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.list, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = listHandler },
        });
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.read, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = readHandler },
        });
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.create, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = createHandler },
        });
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.save, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = saveHandler },
        });
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.rename, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = renameHandler },
        });
        _ = try builder.withCommand(.{
            .descriptor = .{ .name = CommandNames.delete, .plugin_id = MODULE_NAME, .scoped_args = &.{} },
            .handler = .{ .ptr = @ptrCast(self), .call = deleteHandler },
        });
    }
};

fn listHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var guarded_root = try workspace_module.resolveGuardedPath(context.allocator, ".", .{ .allow_directory = true, .require_markdown = false });
    defer guarded_root.deinit();

    var notes = try collectNotes(context.allocator, guarded_root.absolute_path, guarded_root.absolute_path);
    defer freeNotes(context.allocator, &notes);

    std.mem.sort(NoteSummary, notes.items, {}, sortNotes);
    return encodeNotes(context.allocator, notes.items);
}

fn readHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var parsed = try parseReadRequest(context);
    defer parsed.deinit();

    var guarded = workspace_module.resolveGuardedPath(context.allocator, parsed.value.path, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer guarded.deinit();

    var document = try buildNoteDocument(context.allocator, guarded.absolute_path, guarded.workspace_root);
    defer document.deinit(context.allocator);
    return encodeNoteDocument(context.allocator, &document);
}

fn createHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var parsed = try parseCreateRequest(context);
    defer parsed.deinit();

    const prepared = try prepareCreateRequest(context.allocator, parsed.value);
    defer prepared.deinit(context.allocator);

    var guarded = workspace_module.resolveGuardedPath(context.allocator, prepared.path, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.ValueOutOfRange,
        else => return err,
    };
    defer guarded.deinit();

    if (fileExistsAbsolute(guarded.absolute_path)) return error.NoteAlreadyExists;

    const initial_content = try buildInitialMarkdown(context.allocator, prepared.title);
    defer context.allocator.free(initial_content);
    try createMarkdownFile(guarded.absolute_path, initial_content);

    var document = try buildNoteDocument(context.allocator, guarded.absolute_path, guarded.workspace_root);
    defer document.deinit(context.allocator);
    return encodeNoteDocument(context.allocator, &document);
}

fn saveHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var parsed = try parseSaveRequest(context);
    defer parsed.deinit();

    var guarded = workspace_module.resolveGuardedPath(context.allocator, parsed.value.path, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer guarded.deinit();

    const existing_bytes = std.fs.openFileAbsolute(guarded.absolute_path, .{}) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer existing_bytes.close();
    const current_content = try existing_bytes.readToEndAlloc(context.allocator, 1024 * 1024);
    defer context.allocator.free(current_content);

    const split = try splitFrontmatter(context.allocator, current_content);
    defer context.allocator.free(split.body);
    defer context.allocator.free(split.frontmatter_json);
    defer if (split.raw_frontmatter) |value| context.allocator.free(value);

    const next_content = try buildSavedMarkdown(context.allocator, split.raw_frontmatter, parsed.value.body);
    defer context.allocator.free(next_content);
    try overwriteMarkdownFile(guarded.absolute_path, next_content);

    const rewritten = try std.fs.openFileAbsolute(guarded.absolute_path, .{});
    defer rewritten.close();
    const stat = try rewritten.stat();
    return try encodeUpdatedAt(context.allocator, @as(i128, stat.mtime));
}

fn renameHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var parsed = try parseRenameRequest(context);
    defer parsed.deinit();

    var source = workspace_module.resolveGuardedPath(context.allocator, parsed.value.path, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer source.deinit();

    var target = workspace_module.resolveGuardedPath(context.allocator, parsed.value.nextPath, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.ValueOutOfRange,
        else => return err,
    };
    defer target.deinit();

    const normalized_source = try normalizeRelativePath(context.allocator, parsed.value.path);
    defer context.allocator.free(normalized_source);
    const normalized_target = try normalizeRelativePath(context.allocator, parsed.value.nextPath);
    defer context.allocator.free(normalized_target);
    if (std.mem.eql(u8, normalized_source, normalized_target)) return error.ValueOutOfRange;

    if (!fileExistsAbsolute(source.absolute_path)) return error.NoteNotFound;
    if (fileExistsAbsolute(target.absolute_path)) return error.NoteAlreadyExists;
    if (!parentDirExistsAbsolute(target.absolute_path)) return error.ValueOutOfRange;

    try renameAbsolutePath(source.absolute_path, target.absolute_path);
    return try encodeRenameResult(context.allocator, source.workspace_root, source.absolute_path, target.absolute_path);
}

fn deleteHandler(ptr: *anyopaque, context: core.CommandHandlerContext) !core.CommandResult {
    const self: *Module = @ptrCast(@alignCast(ptr));
    const workspace_module = self.workspace_module orelse return error.MissingWorkspaceSelection;

    if (workspace_module.state.getCurrentRoot() == null) return error.MissingWorkspaceSelection;
    var parsed = try parseDeleteRequest(context);
    defer parsed.deinit();

    var guarded = workspace_module.resolveGuardedPath(context.allocator, parsed.value.path, .{ .allow_directory = false, .require_markdown = true, .allow_missing_target = true }) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer guarded.deinit();

    if (!fileExistsAbsolute(guarded.absolute_path)) return error.NoteNotFound;
    try deleteMarkdownFile(guarded.absolute_path);
    return try encodeDeleteResult(context.allocator, guarded.workspace_root, guarded.absolute_path);
}

fn collectNotes(allocator: std.mem.Allocator, workspace_root: []const u8, directory_path: []const u8) !std.ArrayListUnmanaged(NoteSummary) {
    var notes: std.ArrayListUnmanaged(NoteSummary) = .empty;
    errdefer freeNotes(allocator, &notes);

    var dir = try std.fs.openDirAbsolute(directory_path, .{ .iterate = true });
    defer dir.close();

    var iterator = dir.iterate();
    while (try iterator.next()) |entry| {
        const absolute_path = try std.fs.path.join(allocator, &.{ directory_path, entry.name });
        defer allocator.free(absolute_path);

        switch (entry.kind) {
            .directory => {
                var nested = try collectNotes(allocator, workspace_root, absolute_path);
                defer nested.deinit(allocator);
                try notes.appendSlice(allocator, nested.items);
                nested.items.len = 0;
            },
            .file => {
                if (!hasMarkdownExtension(entry.name)) continue;
                try notes.append(allocator, try buildNoteSummary(allocator, workspace_root, absolute_path));
            },
            else => {},
        }
    }

    return notes;
}

fn buildNoteDocument(allocator: std.mem.Allocator, absolute_path: []const u8, workspace_root: []const u8) !NoteDocument {
    const file = std.fs.openFileAbsolute(absolute_path, .{}) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        else => return err,
    };
    defer file.close();

    const stat = try file.stat();
    const raw_relative_path = try std.fs.path.relative(allocator, workspace_root, absolute_path);
    defer allocator.free(raw_relative_path);
    const relative_path = try normalizeRelativePath(allocator, raw_relative_path);
    errdefer allocator.free(relative_path);

    const bytes = try file.readToEndAlloc(allocator, 1024 * 1024);
    defer allocator.free(bytes);

    const split = try splitFrontmatter(allocator, bytes);
    errdefer allocator.free(split.body);
    errdefer allocator.free(split.frontmatter_json);
    errdefer if (split.raw_frontmatter) |value| allocator.free(value);
    defer if (split.raw_frontmatter) |value| allocator.free(value);
    const id = try allocator.dupe(u8, relative_path);
    errdefer allocator.free(id);
    const title = if (split.title) |frontmatter_title|
        try allocator.dupe(u8, frontmatter_title)
    else
        try deriveTitle(allocator, relative_path);
    errdefer allocator.free(title);

    return .{
        .id = id,
        .path = relative_path,
        .title = title,
        .body = split.body,
        .frontmatter_json = split.frontmatter_json,
        .updated_at = @as(i128, stat.mtime),
    };
}

fn buildNoteSummary(allocator: std.mem.Allocator, workspace_root: []const u8, absolute_path: []const u8) !NoteSummary {
    const raw_relative_path = try std.fs.path.relative(allocator, workspace_root, absolute_path);
    defer allocator.free(raw_relative_path);
    const relative_path = try normalizeRelativePath(allocator, raw_relative_path);
    errdefer allocator.free(relative_path);

    const file = try std.fs.openFileAbsolute(absolute_path, .{});
    defer file.close();
    const stat = try file.stat();

    const id = try allocator.dupe(u8, relative_path);
    errdefer allocator.free(id);
    const title = try deriveTitle(allocator, relative_path);
    errdefer allocator.free(title);
    const excerpt = try allocator.dupe(u8, "");
    errdefer allocator.free(excerpt);

    return .{
        .id = id,
        .path = relative_path,
        .title = title,
        .updated_at = @as(i128, stat.mtime),
        .excerpt = excerpt,
    };
}

fn parseReadRequest(context: core.CommandHandlerContext) !std.json.Parsed(ReadNoteRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(ReadNoteRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn parseCreateRequest(context: core.CommandHandlerContext) !std.json.Parsed(CreateNoteRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(CreateNoteRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn parseSaveRequest(context: core.CommandHandlerContext) !std.json.Parsed(SaveNoteRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(SaveNoteRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn parseRenameRequest(context: core.CommandHandlerContext) !std.json.Parsed(RenameNoteRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(RenameNoteRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

fn parseDeleteRequest(context: core.CommandHandlerContext) !std.json.Parsed(DeleteNoteRequest) {
    const payload = context.payload_json orelse return error.ValidationFailed;
    return std.json.parseFromSlice(DeleteNoteRequest, context.allocator, payload, .{}) catch |err| switch (err) {
        error.UnknownField => error.UnknownField,
        else => error.ValidationFailed,
    };
}

const FrontmatterSplit = struct {
    body: []u8,
    frontmatter_json: []u8,
    title: ?[]const u8 = null,
    raw_frontmatter: ?[]u8 = null,
};

fn splitFrontmatter(allocator: std.mem.Allocator, content: []const u8) !FrontmatterSplit {
    if (!std.mem.startsWith(u8, content, "---\n")) {
        return .{ .body = try allocator.dupe(u8, content), .frontmatter_json = try allocator.dupe(u8, "{}"), .raw_frontmatter = null };
    }

    const remainder = content[4..];
    const closing = std.mem.indexOf(u8, remainder, "\n---\n") orelse {
        return .{ .body = try allocator.dupe(u8, content), .frontmatter_json = try allocator.dupe(u8, "{}"), .raw_frontmatter = null };
    };

    const raw_frontmatter = std.mem.trim(u8, remainder[0..closing], "\r\n \t");
    const raw_body = remainder[closing + 5 ..];
    const title = extractFrontmatterTitle(raw_frontmatter);
    const frontmatter_json = if (raw_frontmatter.len == 0)
        try allocator.dupe(u8, "{}")
    else blk: {
        const escaped = try workspace.jsonEscape(allocator, raw_frontmatter);
        defer allocator.free(escaped);
        break :blk try std.fmt.allocPrint(allocator, "{{\"raw\":\"{s}\"}}", .{escaped});
    };

    return .{ .body = try allocator.dupe(u8, raw_body), .frontmatter_json = frontmatter_json, .title = title, .raw_frontmatter = if (raw_frontmatter.len == 0) null else try allocator.dupe(u8, raw_frontmatter) };
}

fn extractFrontmatterTitle(raw_frontmatter: []const u8) ?[]const u8 {
    var iterator = std.mem.tokenizeScalar(u8, raw_frontmatter, '\n');
    while (iterator.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (!std.mem.startsWith(u8, trimmed, "title:")) continue;
        const raw_value = std.mem.trim(u8, trimmed[6..], " \t\r");
        return std.mem.trim(u8, raw_value, "\"");
    }
    return null;
}

fn prepareCreateRequest(allocator: std.mem.Allocator, request: CreateNoteRequest) !PreparedCreateRequest {
    const title = blk: {
        if (request.title) |value| {
            const trimmed = std.mem.trim(u8, value, " \t\r\n");
            if (trimmed.len == 0) return error.ValueOutOfRange;
            if (std.mem.indexOfAny(u8, trimmed, "\r\n\t") != null) return error.ValueOutOfRange;
            break :blk try allocator.dupe(u8, trimmed);
        }
        if (request.path) |path_value| {
            const trimmed_path = std.mem.trim(u8, path_value, " \t\r\n");
            if (trimmed_path.len == 0) return error.ValueOutOfRange;
            break :blk try deriveTitle(allocator, trimmed_path);
        }
        return error.ValidationFailed;
    };
    errdefer allocator.free(title);

    const path = blk: {
        if (request.path) |value| {
            const trimmed = std.mem.trim(u8, value, " \t\r\n");
            if (trimmed.len == 0) return error.ValueOutOfRange;
            break :blk try allocator.dupe(u8, trimmed);
        }
        const slug = try sanitizeTitleToSlug(allocator, title);
        defer allocator.free(slug);
        break :blk try std.fmt.allocPrint(allocator, "{s}.md", .{slug});
    };
    errdefer allocator.free(path);

    if (!hasMarkdownExtension(path)) return error.ValueOutOfRange;
    return .{ .path = path, .title = title };
}

fn sanitizeTitleToSlug(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);

    for (input) |ch| {
        if (std.ascii.isAlphanumeric(ch)) {
            try buffer.append(allocator, std.ascii.toLower(ch));
        } else if (buffer.items.len == 0 or buffer.items[buffer.items.len - 1] != '-') {
            try buffer.append(allocator, '-');
        }
    }
    while (buffer.items.len > 0 and buffer.items[buffer.items.len - 1] == '-') {
        _ = buffer.pop();
    }
    if (buffer.items.len == 0) {
        try buffer.appendSlice(allocator, "note");
    }
    return buffer.toOwnedSlice(allocator);
}

fn buildInitialMarkdown(allocator: std.mem.Allocator, title: []const u8) ![]u8 {
    const escaped = try escapeFrontmatterValue(allocator, title);
    defer allocator.free(escaped);
    return std.fmt.allocPrint(allocator, "---\ntitle: \"{s}\"\n---\n\n# {s}\n", .{ escaped, title });
}

fn escapeFrontmatterValue(allocator: std.mem.Allocator, value: []const u8) ![]u8 {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);
    for (value) |ch| {
        switch (ch) {
            '\\' => try writer.writeAll("\\\\"),
            '"' => try writer.writeAll("\\\""),
            else => try writer.writeByte(ch),
        }
    }
    return buffer.toOwnedSlice(allocator);
}

fn fileExistsAbsolute(path: []const u8) bool {
    std.fs.accessAbsolute(path, .{}) catch return false;
    return true;
}

fn parentDirExistsAbsolute(path: []const u8) bool {
    const parent = std.fs.path.dirname(path) orelse return false;
    var dir = std.fs.openDirAbsolute(parent, .{}) catch return false;
    defer dir.close();
    return true;
}

fn createMarkdownFile(path: []const u8, data: []const u8) !void {
    const parent = std.fs.path.dirname(path) orelse return error.ValueOutOfRange;
    const basename = std.fs.path.basename(path);
    var parent_dir = std.fs.openDirAbsolute(parent, .{}) catch return error.ValueOutOfRange;
    defer parent_dir.close();
    const file = parent_dir.createFile(basename, .{ .exclusive = true }) catch |err| switch (err) {
        error.PathAlreadyExists => return error.NoteAlreadyExists,
        else => return err,
    };
    defer file.close();
    try file.writeAll(data);
}

fn overwriteMarkdownFile(path: []const u8, data: []const u8) !void {
    const file = try std.fs.createFileAbsolute(path, .{ .truncate = true });
    defer file.close();
    try file.writeAll(data);
}

fn renameAbsolutePath(source: []const u8, target: []const u8) !void {
    const source_parent = std.fs.path.dirname(source) orelse return error.ValueOutOfRange;
    const source_basename = std.fs.path.basename(source);
    const target_parent = std.fs.path.dirname(target) orelse return error.ValueOutOfRange;
    const target_basename = std.fs.path.basename(target);

    if (std.mem.eql(u8, source_parent, target_parent)) {
        var parent_dir = try std.fs.openDirAbsolute(source_parent, .{});
        defer parent_dir.close();
        parent_dir.rename(source_basename, target_basename) catch |err| switch (err) {
            error.FileNotFound => return error.NoteNotFound,
            error.PathAlreadyExists => return error.NoteAlreadyExists,
            else => return err,
        };
        return;
    }

    std.fs.renameAbsolute(source, target) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        error.PathAlreadyExists => return error.NoteAlreadyExists,
        else => return err,
    };
}

fn deleteMarkdownFile(path: []const u8) !void {
    std.fs.deleteFileAbsolute(path) catch |err| switch (err) {
        error.FileNotFound => return error.NoteNotFound,
        error.IsDir => return error.ValueOutOfRange,
        else => return err,
    };
}

fn buildSavedMarkdown(allocator: std.mem.Allocator, raw_frontmatter: ?[]u8, body: []const u8) ![]u8 {
    if (raw_frontmatter) |value| {
        return std.fmt.allocPrint(allocator, "---\n{s}\n---\n{s}", .{ value, body });
    }
    return allocator.dupe(u8, body);
}

fn normalizeRelativePath(allocator: std.mem.Allocator, raw_relative_path: []const u8) ![]u8 {
    const normalized = try allocator.dupe(u8, raw_relative_path);
    for (normalized) |*ch| {
        if (ch.* == '\\') ch.* = '/';
    }
    return normalized;
}

fn deriveTitle(allocator: std.mem.Allocator, relative_path: []const u8) ![]u8 {
    const stem = std.fs.path.stem(relative_path);
    if (stem.len == 0) return allocator.dupe(u8, relative_path);
    return allocator.dupe(u8, stem);
}

fn hasMarkdownExtension(path: []const u8) bool {
    return std.ascii.eqlIgnoreCase(std.fs.path.extension(path), ".md");
}

fn sortNotes(_: void, lhs: NoteSummary, rhs: NoteSummary) bool {
    if (lhs.updated_at == rhs.updated_at) {
        return std.mem.order(u8, lhs.path, rhs.path) == .lt;
    }
    return lhs.updated_at > rhs.updated_at;
}

fn encodeNotes(allocator: std.mem.Allocator, notes: []const NoteSummary) !core.CommandResult {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buffer.deinit(allocator);
    const writer = buffer.writer(allocator);

    try writer.writeByte('[');
    for (notes, 0..) |note, index| {
        if (index > 0) try writer.writeByte(',');
        const id = try workspace.jsonEscape(allocator, note.id);
        defer allocator.free(id);
        const path = try workspace.jsonEscape(allocator, note.path);
        defer allocator.free(path);
        const title = try workspace.jsonEscape(allocator, note.title);
        defer allocator.free(title);
        const excerpt = try workspace.jsonEscape(allocator, note.excerpt);
        defer allocator.free(excerpt);
        try writer.print("{{\"id\":\"{s}\",\"path\":\"{s}\",\"title\":\"{s}\",\"updatedAt\":{d},\"tags\":[],\"excerpt\":\"{s}\"}}", .{ id, path, title, note.updated_at, excerpt });
    }
    try writer.writeByte(']');

    return .{ .response_json = try buffer.toOwnedSlice(allocator), .owned_response_json = true };
}

fn encodeNoteDocument(allocator: std.mem.Allocator, document: *const NoteDocument) !core.CommandResult {
    const id = try workspace.jsonEscape(allocator, document.id);
    defer allocator.free(id);
    const path = try workspace.jsonEscape(allocator, document.path);
    defer allocator.free(path);
    const title = try workspace.jsonEscape(allocator, document.title);
    defer allocator.free(title);
    const body = try workspace.jsonEscape(allocator, document.body);
    defer allocator.free(body);

    return .{
        .response_json = try std.fmt.allocPrint(allocator, "{{\"id\":\"{s}\",\"path\":\"{s}\",\"title\":\"{s}\",\"body\":\"{s}\",\"frontmatter\":{s},\"updatedAt\":{d}}}", .{ id, path, title, body, document.frontmatter_json, document.updated_at }),
        .owned_response_json = true,
    };
}

fn encodeUpdatedAt(allocator: std.mem.Allocator, updated_at: i128) !core.CommandResult {
    return .{
        .response_json = try std.fmt.allocPrint(allocator, "{{\"updatedAt\":{d}}}", .{updated_at}),
        .owned_response_json = true,
    };
}

fn encodeRenameResult(allocator: std.mem.Allocator, workspace_root: []const u8, previous_absolute: []const u8, next_absolute: []const u8) !core.CommandResult {
    const raw_previous = try std.fs.path.relative(allocator, workspace_root, previous_absolute);
    defer allocator.free(raw_previous);
    const previous_path = try normalizeRelativePath(allocator, raw_previous);
    defer allocator.free(previous_path);
    const raw_next = try std.fs.path.relative(allocator, workspace_root, next_absolute);
    defer allocator.free(raw_next);
    const next_path = try normalizeRelativePath(allocator, raw_next);
    defer allocator.free(next_path);

    const escaped_previous = try workspace.jsonEscape(allocator, previous_path);
    defer allocator.free(escaped_previous);
    const escaped_next = try workspace.jsonEscape(allocator, next_path);
    defer allocator.free(escaped_next);

    return .{
        .response_json = try std.fmt.allocPrint(allocator, "{{\"previousPath\":\"{s}\",\"path\":\"{s}\"}}", .{ escaped_previous, escaped_next }),
        .owned_response_json = true,
    };
}

fn encodeDeleteResult(allocator: std.mem.Allocator, workspace_root: []const u8, absolute_path: []const u8) !core.CommandResult {
    const raw_path = try std.fs.path.relative(allocator, workspace_root, absolute_path);
    defer allocator.free(raw_path);
    const relative_path = try normalizeRelativePath(allocator, raw_path);
    defer allocator.free(relative_path);
    const escaped_path = try workspace.jsonEscape(allocator, relative_path);
    defer allocator.free(escaped_path);

    return .{
        .response_json = try std.fmt.allocPrint(allocator, "{{\"path\":\"{s}\",\"deleted\":true}}", .{escaped_path}),
        .owned_response_json = true,
    };
}

fn freeNotes(allocator: std.mem.Allocator, notes: *std.ArrayListUnmanaged(NoteSummary)) void {
    for (notes.items) |*item| item.deinit(allocator);
    notes.deinit(allocator);
}

test "notes module exposes command source" {
    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    const source = module.commandSource();
    try std.testing.expectEqualStrings(MODULE_NAME, source.module_name);
    try std.testing.expectEqual(@as(usize, 6), source.command_specs.len);
}

test "notes list returns empty array for empty workspace" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);

    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    const result = try listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);
    try std.testing.expectEqualStrings("[]", result.response_json.?);
}

test "notes list returns stable markdown summaries only" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("nested");
    try tmp_dir.dir.writeFile(.{ .sub_path = "z-last.md", .data = "# z" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "nested/a-first.md", .data = "# a" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "ignore.txt", .data = "nope" });

    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);

    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    const result = try listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);

    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, "ignore.txt") == null);
    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, "nested/a-first.md") != null);
    try std.testing.expect(std.mem.indexOf(u8, result.response_json.?, "z-last.md") != null);
}

test "notes list returns error for stale workspace directory" {
    var tmp_dir = std.testing.tmpDir(.{});
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);
    tmp_dir.cleanup();

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);

    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    try std.testing.expectError(error.ValueOutOfRange, listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator }));
}

test "notes list requires current workspace" {
    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    try std.testing.expectError(error.MissingWorkspaceSelection, listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator }));
}

test "notes read returns note document for markdown file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "---\ntitle: Demo\n---\n# Body\nHello" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const result = try readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.md\"}" });
    defer if (result.owned_response_json and result.response_json != null) std.testing.allocator.free(result.response_json.?);
    const Parsed = struct {
        id: []const u8,
        path: []const u8,
        title: []const u8,
        body: []const u8,
        frontmatter: struct { raw: []const u8 },
        updatedAt: i128,
    };
    var parsed = try std.json.parseFromSlice(Parsed, std.testing.allocator, result.response_json.?, .{});
    defer parsed.deinit();
    try std.testing.expectEqualStrings("note.md", parsed.value.path);
    try std.testing.expectEqualStrings("Demo", parsed.value.title);
    try std.testing.expectEqualStrings("# Body\nHello", parsed.value.body);
    try std.testing.expectEqualStrings("title: Demo", parsed.value.frontmatter.raw);
    try std.testing.expect(parsed.value.updatedAt > 0);
}

test "notes read returns note not found for missing file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteNotFound, readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"missing.md\"}" }));
}

test "notes read returns note not found for missing parent directory" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteNotFound, readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"nested/missing.md\"}" }));
}

test "notes read requires current workspace" {
    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    try std.testing.expectError(error.MissingWorkspaceSelection, readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.md\"}" }));
}

test "notes read rejects non markdown path" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.txt", .data = "hello" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.ValueOutOfRange, readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.txt\"}" }));
}

test "notes create creates markdown file visible to list" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const created = try createHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"title\":\"Project Plan\"}" });
    defer if (created.owned_response_json and created.response_json != null) std.testing.allocator.free(created.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, created.response_json.?, "project-plan.md") != null);

    const listed = try listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (listed.owned_response_json and listed.response_json != null) std.testing.allocator.free(listed.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, listed.response_json.?, "project-plan.md") != null);
}

test "notes create supports explicit path and title" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.makePath("notes");
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const created = try createHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"notes/custom.md\",\"title\":\"Custom Title\"}" });
    defer if (created.owned_response_json and created.response_json != null) std.testing.allocator.free(created.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, created.response_json.?, "\"path\":\"notes/custom.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, created.response_json.?, "\"title\":\"Custom Title\"") != null);
}

test "notes create rejects duplicate path" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "# existing" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteAlreadyExists, createHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.md\",\"title\":\"Existing\"}" }));
}

test "notes create requires current workspace" {
    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    try std.testing.expectError(error.MissingWorkspaceSelection, createHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"title\":\"New Note\"}" }));
}

test "notes create rejects empty input" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;
    try std.testing.expectError(error.ValidationFailed, createHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{}" }));
}

test "notes save overwrites body and returns updatedAt" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "note.md", .data = "---\ntitle: Demo\n---\n# Old\n" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const saved = try saveHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.md\",\"body\":\"# Updated\\nBody\"}" });
    defer if (saved.owned_response_json and saved.response_json != null) std.testing.allocator.free(saved.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, saved.response_json.?, "\"updatedAt\":") != null);

    const reread = try readHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"note.md\"}" });
    defer if (reread.owned_response_json and reread.response_json != null) std.testing.allocator.free(reread.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, reread.response_json.?, "# Updated\\nBody") != null);
    try std.testing.expect(std.mem.indexOf(u8, reread.response_json.?, "title: Demo") != null);
}

test "notes save returns note not found for missing file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteNotFound, saveHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"missing.md\",\"body\":\"# x\"}" }));
}

test "notes rename renames markdown file and list reflects new path" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "old.md", .data = "# old" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const renamed = try renameHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"old.md\",\"nextPath\":\"renamed.md\"}" });
    defer if (renamed.owned_response_json and renamed.response_json != null) std.testing.allocator.free(renamed.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, renamed.response_json.?, "\"previousPath\":\"old.md\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, renamed.response_json.?, "\"path\":\"renamed.md\"") != null);

    const listed = try listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (listed.owned_response_json and listed.response_json != null) std.testing.allocator.free(listed.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, listed.response_json.?, "renamed.md") != null);
    try std.testing.expect(std.mem.indexOf(u8, listed.response_json.?, "old.md") == null);
}

test "notes rename rejects existing destination" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "a.md", .data = "# a" });
    try tmp_dir.dir.writeFile(.{ .sub_path = "b.md", .data = "# b" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteAlreadyExists, renameHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"a.md\",\"nextPath\":\"b.md\"}" }));
}

test "notes rename returns note not found for missing source" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteNotFound, renameHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"missing.md\",\"nextPath\":\"renamed.md\"}" }));
}

test "notes delete removes markdown file" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(.{ .sub_path = "trash.md", .data = "# trash" });
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    const deleted = try deleteHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"trash.md\"}" });
    defer if (deleted.owned_response_json and deleted.response_json != null) std.testing.allocator.free(deleted.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, deleted.response_json.?, "\"deleted\":true") != null);

    const listed = try listHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator });
    defer if (listed.owned_response_json and listed.response_json != null) std.testing.allocator.free(listed.response_json.?);
    try std.testing.expect(std.mem.indexOf(u8, listed.response_json.?, "trash.md") == null);
}

test "notes delete returns note not found for missing source" {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    const root = try tmp_dir.dir.realpathAlloc(std.testing.allocator, ".");
    defer std.testing.allocator.free(root);

    var workspace_module = workspace.Module.initWithAllocator(std.testing.allocator);
    defer workspace_module.deinit();
    try workspace_module.state.setCurrentRoot(root);
    var module = Module.init(std.testing.allocator);
    module.workspace_module = &workspace_module;

    try std.testing.expectError(error.NoteNotFound, deleteHandler(@ptrCast(&module), .{ .allocator = std.testing.allocator, .payload_json = "{\"path\":\"missing.md\"}" }));
}
