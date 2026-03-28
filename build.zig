const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const foundation_mod = b.addModule("zigdesk-foundation", .{
        .root_source_file = b.path("packages/zigdesk-foundation/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const runtime_mod = b.addModule("zigdesk-runtime", .{
        .root_source_file = b.path("packages/zigdesk-runtime/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const runtime_native_mod = b.addModule("zigdesk-runtime-native", .{
        .root_source_file = b.path("packages/zigdesk-runtime-native/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    runtime_native_mod.addImport("zigdesk-runtime", runtime_mod);

    const codegen_mod = b.addModule("zigdesk-codegen", .{
        .root_source_file = b.path("packages/zigdesk-codegen/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    codegen_mod.addImport("zigdesk-foundation", foundation_mod);

    const authority_mod = b.addModule("zigdesk-authority", .{
        .root_source_file = b.path("packages/zigdesk-authority/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    authority_mod.addImport("zigdesk-foundation", foundation_mod);
    authority_mod.addImport("zigdesk-codegen", codegen_mod);

    const core_mod = b.addModule("zigdesk-core", .{
        .root_source_file = b.path("packages/zigdesk-core/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    core_mod.addImport("zigdesk-authority", authority_mod);
    core_mod.addImport("zigdesk-runtime", runtime_mod);
    core_mod.addImport("zigdesk-foundation", foundation_mod);
    core_mod.addImport("zigdesk-codegen", codegen_mod);

    const cli_mod = b.addModule("zigdesk-cli", .{
        .root_source_file = b.path("packages/zigdesk-cli/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    cli_mod.addImport("zigdesk-codegen", codegen_mod);

    const bundler_mod = b.addModule("zigdesk-bundler", .{
        .root_source_file = b.path("packages/zigdesk-bundler/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const plugins_mod = b.addModule("zigdesk-plugins", .{
        .root_source_file = b.path("packages/zigdesk-plugins/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    plugins_mod.addImport("zigdesk-core", core_mod);
    plugins_mod.addImport("zigdesk-codegen", codegen_mod);
    plugins_mod.addImport("zigdesk-runtime-native", runtime_native_mod);

    const foundation_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-foundation/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_foundation_tests = b.addRunArtifact(foundation_tests);

    const runtime_test_module = b.createModule(.{
        .root_source_file = b.path("packages/zigdesk-runtime/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const runtime_tests = b.addTest(.{ .root_module = runtime_test_module });
    const run_runtime_tests = b.addRunArtifact(runtime_tests);

    const runtime_native_test_module = b.createModule(.{
        .root_source_file = b.path("packages/zigdesk-runtime-native/src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    runtime_native_test_module.addImport("zigdesk-runtime", runtime_mod);
    const runtime_native_tests = b.addTest(.{ .root_module = runtime_native_test_module });
    const run_runtime_native_tests = b.addRunArtifact(runtime_native_tests);

    const codegen_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-codegen/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    codegen_tests.root_module.addImport("zigdesk-foundation", foundation_mod);
    const run_codegen_tests = b.addRunArtifact(codegen_tests);

    const authority_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-authority/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    authority_tests.root_module.addImport("zigdesk-foundation", foundation_mod);
    authority_tests.root_module.addImport("zigdesk-codegen", codegen_mod);
    const run_authority_tests = b.addRunArtifact(authority_tests);

    const core_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-core/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    core_tests.root_module.addImport("zigdesk-authority", authority_mod);
    core_tests.root_module.addImport("zigdesk-runtime", runtime_mod);
    core_tests.root_module.addImport("zigdesk-foundation", foundation_mod);
    core_tests.root_module.addImport("zigdesk-codegen", codegen_mod);
    core_tests.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    const run_core_tests = b.addRunArtifact(core_tests);

    const cli_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-cli/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    cli_tests.root_module.addImport("zigdesk-codegen", codegen_mod);
    cli_tests.root_module.addImport("zigdesk-bundler", bundler_mod);
    const run_cli_tests = b.addRunArtifact(cli_tests);

    const bundler_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-bundler/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_bundler_tests = b.addRunArtifact(bundler_tests);

    const plugins_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-plugins/src/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    plugins_tests.root_module.addImport("zigdesk-core", core_mod);
    plugins_tests.root_module.addImport("zigdesk-codegen", codegen_mod);
    plugins_tests.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    const run_plugins_tests = b.addRunArtifact(plugins_tests);

    const cli_exe = b.addExecutable(.{
        .name = "zigdesk",
        .root_module = b.createModule(.{
            .root_source_file = b.path("packages/zigdesk-cli/src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    cli_exe.root_module.addImport("zigdesk-codegen", codegen_mod);
    cli_exe.root_module.addImport("zigdesk-bundler", bundler_mod);
    b.installArtifact(cli_exe);

    const smoke_options = b.addOptions();
    smoke_options.addOption(bool, "keep_open", false);

    const windows_native_smoke_exe = b.addExecutable(.{
        .name = "windows-native-smoke",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/windows-native-smoke/src-zig/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    windows_native_smoke_exe.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    windows_native_smoke_exe.root_module.addImport("zigdesk-runtime", runtime_mod);
    windows_native_smoke_exe.root_module.addOptions("smoke_options", smoke_options);
    const run_windows_native_smoke = b.addRunArtifact(windows_native_smoke_exe);

    const smoke_preview_options = b.addOptions();
    smoke_preview_options.addOption(bool, "keep_open", true);

    const hello_smoke_options = b.addOptions();
    hello_smoke_options.addOption(bool, "keep_open", false);
    hello_smoke_options.addOption(bool, "simulate_no_server", false);
    hello_smoke_options.addOption(bool, "simulate_http_404", false);
    hello_smoke_options.addOption(bool, "simulate_no_protocol", false);

    const hello_smoke_preview_options = b.addOptions();
    hello_smoke_preview_options.addOption(bool, "keep_open", true);
    hello_smoke_preview_options.addOption(bool, "simulate_no_server", false);
    hello_smoke_preview_options.addOption(bool, "simulate_http_404", false);
    hello_smoke_preview_options.addOption(bool, "simulate_no_protocol", false);

    const windows_native_smoke_preview_exe = b.addExecutable(.{
        .name = "windows-native-smoke-preview",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/windows-native-smoke/src-zig/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    windows_native_smoke_preview_exe.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    windows_native_smoke_preview_exe.root_module.addImport("zigdesk-runtime", runtime_mod);
    windows_native_smoke_preview_exe.root_module.addOptions("smoke_options", smoke_preview_options);
    const run_windows_native_smoke_preview = b.addRunArtifact(windows_native_smoke_preview_exe);

    const windows_native_smoke_step = b.step("run-windows-native-smoke", "Run Windows native smoke example");
    windows_native_smoke_step.dependOn(&run_windows_native_smoke.step);
    const windows_native_smoke_preview_step = b.step("run-windows-native-smoke-preview", "Run Windows native smoke example and keep window open");
    windows_native_smoke_preview_step.dependOn(&run_windows_native_smoke_preview.step);

    const hello_dev_smoke_exe = b.addExecutable(.{
        .name = "hello-dev-smoke",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/hello/src-zig/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    hello_dev_smoke_exe.root_module.addImport("zigdesk-core", core_mod);
    hello_dev_smoke_exe.root_module.addImport("zigdesk-runtime", runtime_mod);
    hello_dev_smoke_exe.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    hello_dev_smoke_exe.root_module.addImport("zigdesk-plugins", plugins_mod);
    hello_dev_smoke_exe.root_module.addOptions("hello_smoke_options", hello_smoke_options);
    const run_hello_dev_smoke = b.addRunArtifact(hello_dev_smoke_exe);

    const hello_dev_smoke_preview_exe = b.addExecutable(.{
        .name = "hello-dev-smoke-preview",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/hello/src-zig/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    hello_dev_smoke_preview_exe.root_module.addImport("zigdesk-core", core_mod);
    hello_dev_smoke_preview_exe.root_module.addImport("zigdesk-runtime", runtime_mod);
    hello_dev_smoke_preview_exe.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    hello_dev_smoke_preview_exe.root_module.addImport("zigdesk-plugins", plugins_mod);
    hello_dev_smoke_preview_exe.root_module.addOptions("hello_smoke_options", hello_smoke_preview_options);
    const run_hello_dev_smoke_preview = b.addRunArtifact(hello_dev_smoke_preview_exe);

    const hello_dev_smoke_step = b.step("run-hello-dev-smoke", "Run hello example against a real local dev URL");
    hello_dev_smoke_step.dependOn(&run_hello_dev_smoke.step);
    const hello_dev_smoke_preview_step = b.step("run-hello-dev-smoke-preview", "Run hello example against a real local dev URL and keep the window open");
    hello_dev_smoke_preview_step.dependOn(&run_hello_dev_smoke_preview.step);

    const notegen_desktop_prototype_exe = b.addExecutable(.{
        .name = "notegen-desktop-prototype",
        .root_module = b.createModule(.{
            .root_source_file = b.path("apps/notegen-desktop/src-zig/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    notegen_desktop_prototype_exe.root_module.addImport("zigdesk-core", core_mod);
    notegen_desktop_prototype_exe.root_module.addImport("zigdesk-foundation", foundation_mod);
    notegen_desktop_prototype_exe.root_module.addImport("zigdesk-codegen", codegen_mod);
    notegen_desktop_prototype_exe.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    notegen_desktop_prototype_exe.root_module.addImport("zigdesk-plugins", plugins_mod);
    b.installArtifact(notegen_desktop_prototype_exe);
    const run_notegen_desktop_prototype = b.addRunArtifact(notegen_desktop_prototype_exe);

    const notegen_desktop_prototype_step = b.step("run-notegen-desktop-prototype", "Run standalone notegen desktop prototype");
    notegen_desktop_prototype_step.dependOn(&run_notegen_desktop_prototype.step);

    const notegen_desktop_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("apps/notegen-desktop/src-zig/root.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    notegen_desktop_tests.root_module.addImport("zigdesk-core", core_mod);
    notegen_desktop_tests.root_module.addImport("zigdesk-foundation", foundation_mod);
    notegen_desktop_tests.root_module.addImport("zigdesk-codegen", codegen_mod);
    notegen_desktop_tests.root_module.addImport("zigdesk-runtime-native", runtime_native_mod);
    notegen_desktop_tests.root_module.addImport("zigdesk-plugins", plugins_mod);
    const run_notegen_desktop_tests = b.addRunArtifact(notegen_desktop_tests);

    const notegen_desktop_tests_step = b.step("test-notegen-desktop-prototype", "Run notegen desktop prototype host skeleton tests");
    notegen_desktop_tests_step.dependOn(&run_notegen_desktop_tests.step);

    const test_step = b.step("test", "Run zigdesk foundation, runtime, runtime-native, codegen, authority, core, cli, bundler, and plugin tests");
    test_step.dependOn(&run_foundation_tests.step);
    test_step.dependOn(&run_runtime_tests.step);
    test_step.dependOn(&run_runtime_native_tests.step);
    test_step.dependOn(&run_codegen_tests.step);
    test_step.dependOn(&run_authority_tests.step);
    test_step.dependOn(&run_core_tests.step);
    test_step.dependOn(&run_cli_tests.step);
    test_step.dependOn(&run_bundler_tests.step);
    test_step.dependOn(&run_plugins_tests.step);
    test_step.dependOn(&run_notegen_desktop_tests.step);
}
