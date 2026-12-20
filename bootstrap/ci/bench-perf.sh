#!/usr/bin/env bash
# bench-perf.sh - C/Rust/L-Sys instruction-count comparison (H-LS-9 evidence).
#
# v2.1 (F1, 2026-12-20) - the optimization level is overridable:
#   BENCH_CLANG_OPT (default -O2) / BENCH_RUST_OPT (rustc opt-level,
#   default -O = level 2), applied to ALL THREE arms like-for-like.
#   Purpose: a supplementary -O1 face for categories the -O2 face
#   DCEs to nothing (allocator/maintenance: slab-growth.c folds to 2
#   instructions at -O2 — a measurement artifact, not a cost
#   difference; V5 §4). The DEFAULT run is unchanged = the V4 frozen
#   protocol's v2 face.
#
# v2 (V3, 2026-12-20) - the prelude-strip measurement face:
#   1. label-scoped counting: instructions are attributed to the function
#      block they belong to. The v1 whole-file grep counted COFF/ELF
#      assembly directives too (.def/.scl/.type/.endef ride every
#      function; ~50 directive lines whatever the arm) - the rerun
#      report's "prelude ~50 instructions" was mostly this noise: at
#      -O2 unused static skeleton functions are dead-stripped and a
#      skeleton survivor weighs ~3 instructions (ls_panic).
#   2. L-Sys prelude strip: the runtime skeleton's emitted functions
#      (ls_alloc/ls_free/ls_panic/atomic_/mmio_/clock_now_ms/ls_spawn/
#      ls_join/irq_/raise_irq/_start) are excluded from the L-Sys user
#      column - the C/Rust arms carry no codegen-emitted runtime
#      skeleton, so the stripped column is the like-for-like face.
#   3. both variants measured: the v1 `for variant in base maintenance`
#      loop let the last iteration overwrite the sources - every row was
#      silently the maintenance variant; each row is now an explicit
#      (category, variant) pair.
#
# Compiles each arm to assembly (-S) and counts instruction lines
# (label-scoped, comments/directives excluded). This avoids CRT startup
# overhead and measures user-code instruction count.
#
# Usage: bash bootstrap/ci/bench-perf.sh
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

CLANG="${CLANG:-clang}"
RUSTC="${RUSTC:-rustc}"
LS_SEM="tools/ls-sem/target/debug/ls-sem.exe"
TMP=".temp/bench-perf"
mkdir -p "$TMP"

# F1: the opt-level override face (defaults = the v2/-O2 protocol)
CLANG_OPT="${BENCH_CLANG_OPT:--O2}"
if [ -n "${BENCH_RUST_OPT:-}" ]; then
    RUST_OPT="-C opt-level=$BENCH_RUST_OPT"
else
    RUST_OPT="-O"
fi

# fannkuch (2026-12-21): the CLBG anchor port — the first external
# category (The Benchmarks Game's fannkuch-redux caliber; base =
# checksum face, maintenance = +max-flip tracking). The 8 frozen
# categories above stay the V6 equal-work table's enumeration; this
# 9th is the external-anchor face (results reported separately).
CATEGORIES=(allocator classify http lock-free-queue parser ring-buffer scheduler simple-driver fannkuch)

# the runtime skeleton's function set (bench codegen --target hosted;
# prefix-matched - the intrinsics carry type-suffix names)
count_scope() {
    # $1 = .s file, $2 = scope: "all" | "strip-skeleton"
    # prints one integer: the instruction count in the requested scope
    awk -v scope="$2" '
    function isskeleton(n) {
        if (scope != "strip-skeleton") return 0
        return n ~ /^(ls_alloc|ls_free|ls_panic|ls_exit|ls_spawn|ls_join|ls_malloc|ls_free_all|atomic_|mmio_|clock_now_ms|irq_register|irq_regs_init|raise_irq|_start|_init|_fini)/
    }
    # a function label: a bare `name:` at column 0 (COFF may trail a comment)
    /^[A-Za-z_$][A-Za-z0-9_$.]*:/ {
        lbl = $0; sub(/:.*/, "", lbl)
        inskel = isskeleton(lbl)
        infn = 1
        next
    }
    !infn { next }
    {
        s = $0
        sub(/^[ \t]+/, "", s)
        if (s == "") next
        if (s ~ /^[.#@;%\/]/) next
        total++
        if (!inskel) user++
    }
    END {
        if (scope == "strip-skeleton") printf "%d\n", user + 0
        else printf "%d\n", total + 0
    }' "$1"
}

echo "opt face: clang ${CLANG_OPT} / rustc ${RUST_OPT}"
echo "category/variant | C | Rust | L-Sys | L-Sys(strip) | strip/C | strip/Rust"
echo "-----------------|---|------|-------|--------------|---------|---------"

for cat in "${CATEGORIES[@]}"; do
    for variant in base maintenance; do
        c_src=$(ls tests/bench/$cat/$variant/c-ref/*.c 2>/dev/null | head -1)
        rust_src=$(ls tests/bench/$cat/$variant/rust-ref/*.rs 2>/dev/null | head -1)
        ls_src=$(ls tests/bench/$cat/$variant/ls-ref/*.ls 2>/dev/null | head -1)

        c_count="n/a"
        if [ -n "$c_src" ]; then
            $CLANG $CLANG_OPT -S "$c_src" -o "$TMP/c_${cat}_${variant}.s" 2>/dev/null
            [ $? -eq 0 ] && c_count=$(count_scope "$TMP/c_${cat}_${variant}.s" all)
        fi

        rust_count="n/a"
        if [ -n "$rust_src" ]; then
            $RUSTC --edition 2021 --crate-type bin $RUST_OPT --emit asm "$rust_src" -o "$TMP/r_${cat}_${variant}.s" 2>/dev/null
            [ $? -eq 0 ] && rust_count=$(count_scope "$TMP/r_${cat}_${variant}.s" all)
        fi

        ls_count="n/a"
        ls_strip="n/a"
        if [ -n "$ls_src" ]; then
            "$LS_SEM" codegen "$ls_src" --target hosted > "$TMP/ls_${cat}_${variant}.c" 2>/dev/null
            if [ $? -eq 0 ]; then
                $CLANG $CLANG_OPT -S "$TMP/ls_${cat}_${variant}.c" -o "$TMP/ls_${cat}_${variant}.s" 2>/dev/null
                if [ $? -eq 0 ]; then
                    ls_count=$(count_scope "$TMP/ls_${cat}_${variant}.s" all)
                    ls_strip=$(count_scope "$TMP/ls_${cat}_${variant}.s" strip-skeleton)
                fi
            fi
        fi

        ls_c="n/a"
        ls_r="n/a"
        if [ "$c_count" != "n/a" ] && [ "$ls_strip" != "n/a" ] && [ "$c_count" != "0" ]; then
            ls_c=$(awk "BEGIN {printf \"%.2f\", $ls_strip / $c_count}")
        fi
        if [ "$rust_count" != "n/a" ] && [ "$ls_strip" != "n/a" ] && [ "$rust_count" != "0" ]; then
            ls_r=$(awk "BEGIN {printf \"%.2f\", $ls_strip / $rust_count}")
        fi

        printf "%-16s | %5s | %6s | %5s | %12s | %7s | %8s\n" \
            "$cat/$variant" "$c_count" "$rust_count" "$ls_count" "$ls_strip" "$ls_c" "$ls_r"
    done
done
