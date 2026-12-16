#!/usr/bin/env bash
# bench-perf.sh - C/Rust/L-Sys instruction-count comparison (H-LS-9 evidence).
# Compiles each arm to assembly (-S) and counts instruction lines (excluding
# comments/directives). This avoids CRT startup overhead and measures only
# user-code instruction count.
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

CATEGORIES=(allocator classify http lock-free-queue parser ring-buffer scheduler simple-driver)

count_asm() {
    # count instruction lines: non-empty, non-comment, non-directive
    grep -cvE '^\s*(//|/\*|\*|#|@|;|$)' "$1" 2>/dev/null || echo 0
}

echo "category | C | Rust | L-Sys | L-Sys/C | L-Sys/Rust"
echo "---------|---|------|-------|---------|---------"

for cat in "${CATEGORIES[@]}"; do
    c_src=""
    rust_src=""
    ls_src=""
    for variant in base maintenance; do
        c_src=$(ls tests/bench/$cat/$variant/c-ref/*.c 2>/dev/null | head -1)
        rust_src=$(ls tests/bench/$cat/$variant/rust-ref/*.rs 2>/dev/null | head -1)
        ls_src=$(ls tests/bench/$cat/$variant/ls-ref/*.ls 2>/dev/null | head -1)
    done

    # C: compile to assembly
    c_count="n/a"
    if [ -n "$c_src" ]; then
        $CLANG -O2 -S "$c_src" -o "$TMP/c_$cat.s" 2>/dev/null
        if [ $? -eq 0 ]; then
            c_count=$(count_asm "$TMP/c_$cat.s")
        fi
    fi

    # Rust: compile to assembly
    rust_count="n/a"
    if [ -n "$rust_src" ]; then
        $RUSTC --edition 2021 --crate-type bin -O --emit asm "$rust_src" -o "$TMP/r_$cat.s" 2>/dev/null
        if [ $? -eq 0 ]; then
            rust_count=$(count_asm "$TMP/r_$cat.s")
        fi
    fi

    # L-Sys: codegen -> C -> assembly
    ls_count="n/a"
    if [ -n "$ls_src" ]; then
        $LS_SEM codegen "$ls_src" --target hosted > "$TMP/ls_$cat.c" 2>/dev/null
        if [ $? -eq 0 ]; then
            $CLANG -O2 -S "$TMP/ls_$cat.c" -o "$TMP/ls_$cat.s" 2>/dev/null
            if [ $? -eq 0 ]; then
                ls_count=$(count_asm "$TMP/ls_$cat.s")
            fi
        fi
    fi

    # ratios
    ls_c="n/a"
    ls_r="n/a"
    if [ "$c_count" != "n/a" ] && [ "$ls_count" != "n/a" ] && [ "$c_count" != "0" ]; then
        ls_c=$(awk "BEGIN {printf \"%.2f\", $ls_count / $c_count}")
    fi
    if [ "$rust_count" != "n/a" ] && [ "$ls_count" != "n/a" ] && [ "$rust_count" != "0" ]; then
        ls_r=$(awk "BEGIN {printf \"%.2f\", $ls_count / $rust_count}")
    fi

    printf "%-16s | %5s | %6s | %5s | %7s | %8s\n" "$cat" "$c_count" "$rust_count" "$ls_count" "$ls_c" "$ls_r"
done
