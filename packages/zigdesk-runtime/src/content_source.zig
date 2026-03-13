const std = @import("std");

pub const ContentSourceKind = enum {
    dev_server,
    bundled_dir,

    pub fn asText(self: ContentSourceKind) []const u8 {
        return switch (self) {
            .dev_server => "dev_server",
            .bundled_dir => "bundled_dir",
        };
    }
};

pub const ContentSource = union(ContentSourceKind) {
    dev_server: []const u8,
    bundled_dir: []const u8,

    pub fn kind(self: ContentSource) ContentSourceKind {
        return std.meta.activeTag(self);
    }

    pub fn value(self: ContentSource) []const u8 {
        return switch (self) {
            .dev_server => |source_value| source_value,
            .bundled_dir => |source_value| source_value,
        };
    }
};

test "content source preserves kind and value" {
    const dev = ContentSource{ .dev_server = "http://localhost:5173" };
    try std.testing.expect(dev.kind() == .dev_server);
    try std.testing.expectEqualStrings("http://localhost:5173", dev.value());

    const bundled = ContentSource{ .bundled_dir = "./dist" };
    try std.testing.expect(bundled.kind() == .bundled_dir);
    try std.testing.expectEqualStrings("./dist", bundled.value());
}
