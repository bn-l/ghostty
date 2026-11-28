const GhosttyXCFramework = @This();

const std = @import("std");
const Config = @import("Config.zig");
const SharedDeps = @import("SharedDeps.zig");
const GhosttyLib = @import("GhosttyLib.zig");
const XCFrameworkStep = @import("XCFrameworkStep.zig");
const Target = @import("xcframework.zig").Target;

xcframework: *XCFrameworkStep,
target: Target,

pub fn init(
    b: *std.Build,
    deps: *const SharedDeps,
    target: Target,
) !GhosttyXCFramework {
    // Universal macOS build
    const macos_universal = try GhosttyLib.initMacOSUniversal(b, deps);

    // Native macOS build
    const macos_native = try GhosttyLib.initStatic(b, &try deps.retarget(
        b,
        Config.genericMacOSTarget(b, null),
    ));

    // Generate a headers directory with only ghostty.h and the module
    // map. We can't use include/ directly because it also contains the
    // libghostty-vt headers under include/ghostty/, which would trigger
    // "umbrella header does not include header" warnings from Clang's
    // module system.
    const wf = b.addWriteFiles();
    _ = wf.addCopyFile(b.path("include/ghostty.h"), "ghostty.h");
    _ = wf.addCopyFile(b.path("include/module.modulemap"), "module.modulemap");
    const headers = wf.getDirectory();

    const macos_universal_library: XCFrameworkStep.Library = .{
        .library = macos_universal.output,
        .headers = headers,
        .dsym = macos_universal.dsym,
    };

    // The iOS libraries are only configured for the mobile target so the
    // macOS-only targets never need the iOS SDK.
    const libraries: []const XCFrameworkStep.Library = switch (target) {
        .universal => try b.allocator.dupe(XCFrameworkStep.Library, &.{
            macos_universal_library,
        }),

        .mobile => try b.allocator.dupe(XCFrameworkStep.Library, &.{
            macos_universal_library,
            try iosLibrary(b, deps, headers, .device),
            try iosLibrary(b, deps, headers, .simulator),
        }),

        .native => try b.allocator.dupe(XCFrameworkStep.Library, &.{.{
            .library = macos_native.output,
            .headers = headers,
            .dsym = macos_native.dsym,
        }}),
    };

    // The xcframework wraps our ghostty library so that we can link
    // it to the final app built with Swift.
    const xcframework = XCFrameworkStep.create(b, .{
        .name = "GhosttyKit",
        .out_path = .{ .source_tree = "macos/GhosttyKit.xcframework" },
        .libraries = libraries,
    });

    return .{
        .xcframework = xcframework,
        .target = target,
    };
}

const IOSVariant = enum { device, simulator };

fn iosLibrary(
    b: *std.Build,
    deps: *const SharedDeps,
    headers: std.Build.LazyPath,
    variant: IOSVariant,
) !XCFrameworkStep.Library {
    const lib = try GhosttyLib.initStatic(b, &try deps.retarget(
        b,
        b.resolveTargetQuery(switch (variant) {
            .device => .{
                .cpu_arch = .aarch64,
                .os_tag = .ios,
                .os_version_min = Config.osVersionMin(.ios),
                .abi = null,
            },
            .simulator => .{
                .cpu_arch = .aarch64,
                .os_tag = .ios,
                .os_version_min = Config.osVersionMin(.ios),
                .abi = .simulator,

                // We force the Apple CPU model because the simulator
                // doesn't support the generic CPU model as of Zig 0.14 due
                // to missing "altnzcv" instructions, which is false.
                .cpu_model = .{ .explicit = &std.Target.aarch64.cpu.apple_a17 },
            },
        }),
    ));

    return .{
        .library = lib.output,
        .headers = headers,
        .dsym = lib.dsym,
    };
}

pub fn install(self: *const GhosttyXCFramework) void {
    const b = self.xcframework.step.owner;
    self.addStepDependencies(b.getInstallStep());
}

pub fn addStepDependencies(
    self: *const GhosttyXCFramework,
    other_step: *std.Build.Step,
) void {
    other_step.dependOn(self.xcframework.step);
}
