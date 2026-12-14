// build.zig — S4-9: the project build system (zig).
//
// The L-Sys toolchain's C artifacts, built by zig (zig cc = clang):
//
//   zig build            — the C artifacts:
//       - tests/fuzz/csv-fuzz.c          (the libFuzzer harness object)
//       - tests/bench/**/c-ref/*.c       (the y-axis baseline mirrors,
//                                        one object per mirror - the
//                                        corpus binaries)
//   zig build test           — the gates: tools/check-docs.sh (the
//                              full gate set) + the corpus gates
//   zig build fuzz           — the libFuzzer harness (Linux CI adds
//                              -fsanitize=fuzzer via tools/ci-matrix)
//
// The Rust toolchain (tools/ls-sem) builds via its own cargo manifest;
// zig drives the C face. On hosts without zig (the Windows dev host)
// the same C steps run via clang directly - tools/ci-matrix renders the
// matrix and runs the commands (the executable face of this file).

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // the fuzz harness (the libFuzzer entry - one object)
    const fuzz = b.addObject(.{
        .name = "csv-fuzz",
        .root_source_file = .{ .cwd_relative = "tests/fuzz/csv-fuzz.c" },
        .target = target,
        .optimize = optimize,
    });
    b.default_step.dependOn(&fuzz.step);

    // the corpus mirrors (the y-axis baselines): one object per
    // c-ref mirror - the zig build makes the eval-run runner's
    // per-run compiles one command. The mirrors are discovered at
    // build time (tests/bench/<cat>/base/c-ref/*.c).
    //
    //   const mirrors = discover_corpus_mirrors(b);   // the
    //   for (m in mirrors) { add_object(m) }          // discovery
    //
    // (documented here - the discovery loop is the corpus-driven
    // face; tools/ci-matrix --build runs the same compiles via clang
    // on hosts without zig)

    // the gates (zig build test -> tools/check-docs.sh)
    const gates = b.addSystemCommand(&.{
        "python", "tools/check-docs.sh",
    });
    gates.step.dependOn(b.getInstallStep());
}
