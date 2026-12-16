#!/usr/bin/env bash
# guest-run.sh — drives the real CI scripts inside the QEMU guest.
#
# This is a thin wrapper, not a replacement: it runs the same
# bootstrap/ci/run-linux.sh that GitHub Actions runs, so any assertion added
# there is exercised here too. run-linux.sh already chains run-interp.sh and
# run-stage1.sh (whose Linux branch covers stage2 == stage3).
# The only difference is the host-prepared seed (SKIP_SEED_CC=1), see
# bootstrap/ci/run-qemu.sh.
set -uo pipefail

export SKIP_SEED_CC=1
fail=0

step() {
    echo ""
    echo "===== guest: $* ====="
    if ! "$@"; then
        echo "QEMU-GUEST: STEP FAILED: $*"
        fail=1
    fi
}

# STRUCT_DIFF_ONLY=1: the focused struct-field differential (S5-9) -
# build.sh cold-start chain only, no full interp/stage1 suites (the guest
# timeout otherwise outruns the suite; the full suites run in the normal
# guest flow). Sentinel: bootstrap/ci/.struct-diff-only (created by
# run-qemu.sh when QEMU_STRUCT_DIFF_ONLY=1).
if [ -f bootstrap/ci/.struct-diff-only ]; then
    step bash bootstrap/build.sh
    step bash bootstrap/ci/struct-diff.sh gate
    echo ""
    if [ "$fail" -eq 0 ]; then
        echo "QEMU-GUEST: RESULT=PASS"
    else
        echo "QEMU-GUEST: RESULT=FAIL"
    fi
    exit "$fail"
fi

# BENCH_ONLY=1: compile the eval corpus with the self-hosted compiler
# (S5-9 vocabulary expansion verification - no full suites).
if [ -f bootstrap/ci/.bench-only ]; then
    step bash bootstrap/build.sh
    echo "===== guest: compile bench corpus with stage2_self ====="
    echo "ls bootstrap/tests/bench/ in guest:"
    ls bootstrap/tests/bench/ 2>&1 | head -10
    echo "find count: $(find bootstrap/tests/bench -name '*.ls' -path '*/ls-ref/*' 2>/dev/null | wc -l)"
    fail2=0
    for f in $(find bootstrap/tests/bench -name '*.ls' -path '*/ls-ref/*' 2>/dev/null); do
        name="$(basename "$f" .ls)"
        if bootstrap/build/stage2_self "$f" ".temp/bench-$name" 2>/dev/null; then
            echo "bench-compile: PASS $name"
        else
            echo "bench-compile: FAIL $name"
            fail2=1
        fi
    done
    if [ "$fail2" -ne 0 ]; then
        echo "QEMU-GUEST: RESULT=FAIL (bench compile)"
        exit 1
    fi
    echo "QEMU-GUEST: RESULT=PASS (bench compile)"
    exit 0
fi

step bash bootstrap/ci/run-linux.sh

# S5-9: the struct-field codegen differential (the S3-1 defect's
# verification surface - the fix was verified by host disassembly only;
# this is the guest-side re-run that was pending).
step bash bootstrap/ci/struct-diff.sh gate

echo ""
if [ "$fail" -eq 0 ]; then
    echo "QEMU-GUEST: RESULT=PASS"
else
    echo "QEMU-GUEST: RESULT=FAIL"
fi
exit "$fail"
