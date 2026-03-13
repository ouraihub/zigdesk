const std = @import("std");

pub const MODULE_NAME = "bundler";

pub const bundle = @import("bundle.zig");

pub const BundleOptions = bundle.BundleOptions;
pub const BundleReport = bundle.BundleReport;
pub const UpdaterMetadata = bundle.UpdaterMetadata;
pub const bundleDir = bundle.bundleDir;

test {
    std.testing.refAllDecls(@This());
}

test "bundler root exports dir target bundler" {
    try std.testing.expectEqualStrings("bundler", MODULE_NAME);
}
