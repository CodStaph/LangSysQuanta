#!/usr/bin/env bash
# struct-diff.sh — S5-9: the struct-field codegen differential surface.
#
# STATUS (2026-12-16): the S3-1 defect (results/S3-1-desseed.md §3 layer 2)
# was FIXED in source on 2026-12-04 (sl_find/var_find lookup order,
# 60-parse-expr.ls; host disassembly verified) - the QEMU guest self-diff
# re-run was PENDING and this surface IS that verification: with the fix,
# gate mode expects 0 divergences; a divergence means the fix regressed.
# The original defect shape:
# compiler (build/stage2_self) FAILS to compile struct field access
# (`struct: unknown field`) while the seed-built reference succeeds. The
# fixed-point cannot expose it (names_stage.ls itself has no struct field
# access), so the verification surface is a DIFFERENTIAL: the same struct
# corpus compiled (and executed) by both compilers, behavior-compared.
#
# Faces per corpus program:
#   compile-rc   both compilers' compile exit codes (the defect signature:
#               self rc=4 `struct: unknown field` vs reference rc=0)
#   behavior     both products executed (guest), exit code + stdout compared
#               (products are NOT byte-compared: seed codegen and
#               names_stage codegen legitimately differ byte-wise - ddc.sh)
#
# Modes:
#   gate (default)  divergences must exactly match bootstrap/ci/ddc-known-gaps.txt
#   enumerate      print the table, always exit 0 (baseline collection)
#   ref-only       Windows dry-run: only the reference (seed) side compiles
#                  and interprets; the self side is scripted for the Linux
#                  runner (no ELF execution on the Windows dev host)
#
# Corpus: tests/struct-diff/*.ls + bootstrap/bls/tests/structs.ls.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

MODE="${1:-gate}"
CORPUS=(bootstrap/tests/struct-diff/field-write.ls bootstrap/tests/struct-diff/field-read.ls
        bootstrap/tests/struct-diff/interleave.ls bootstrap/bls/tests/structs.ls)
GAPS="bootstrap/ci/ddc-known-gaps.txt"
OUT=".temp/struct-diff"
REF_TAG="seed"
SELF_TAG="stage2_self"

case "$(uname -s 2>/dev/null || echo unknown)" in
  *MINGW*|*MSYS*|*CYGWIN*|*Windows*)
    SEED="bootstrap/seed/seed.exe"
    SELF="build/stage2_self"   # unused in ref-only mode
    ;;
  *)
    SEED="${STRUCT_DIFF_SEED:-bootstrap/seed/seed}"
    SELF="${STRUCT_DIFF_SELF:-bootstrap/build/stage2_self}"
    ;;
esac

mkdir -p "$OUT"

run_ref() { # src out -> rc (compile; ref-only mode also interprets)
  local src="$1" out="$2" rc
  "$SEED" "$src" -o "$out" 2>/dev/null
  rc=$?
  if [ "$MODE" = "ref-only" ] && [ $rc -eq 0 ]; then
    local expect
    case "$src" in
      *field-write*) expect="field-write ok" ;;
      *field-read*)  expect="field-read ok" ;;
      *interleave*) expect="interleave ok" ;;
      *structs*)    expect="struct ok" ;;
      *)            expect="" ;;
    esac
    local got
    got="$("$SEED" --run "$src" 2>/dev/null | tr -d '\r' | head -1)"
    if [ "$got" != "$expect" ]; then
      echo "struct-diff: REF-INTERP MISMATCH $src: got '$got' want '$expect'"
      rc=9
    fi
  fi
  return $rc
}

rows=()
for src in "${CORPUS[@]}"; do
  name="$(basename "$src" .ls)"
  if [ ! -f "$src" ]; then
    echo "struct-diff: MISSING corpus $src"
    exit 2
  fi
  rrc=0; src_=0
  run_ref "$src" "$OUT/$name.ref" || rrc=$?
  if [ "$MODE" != "ref-only" ]; then
    "$SELF" "$src" "$OUT/$name.self" 2>/dev/null || src_=$?
  fi
  status="ok"
  if [ "$rrc" -ne 0 ] || [ "$src_" -ne 0 ]; then status="DIVERGE"; fi
  # behavior face (gate mode): both products executed, exit code + stdout
  # compared (the reference's expected stdout is asserted in ref-only mode).
  if [ "$MODE" = "gate" ] && [ "$rrc" -eq 0 ] && [ "$src_" -eq 0 ]; then
    rbc=0; sbc=0
    "$OUT/$name.ref" > "$OUT/$name.ref.out" 2>/dev/null || rbc=$?
    "$OUT/$name.self" > "$OUT/$name.self.out" 2>/dev/null || sbc=$?
    if [ "$rbc" -ne "$sbc" ] || ! cmp -s "$OUT/$name.ref.out" "$OUT/$name.self.out"; then
      status="DIVERGE-BEHAVIOR"
    fi
  fi
  rows+=("$name: ref_rc=$rrc self_rc=$src_ $status")
done

echo "struct-diff: corpus ${#CORPUS[@]} programs ($MODE mode)"
for r in "${rows[@]}"; do echo "struct-diff: $r"; done

if [ "$MODE" = "enumerate" ]; then
  echo "struct-diff: RESULT=ENUMERATED"
  exit 0
fi

if [ "$MODE" = "ref-only" ]; then
  fails=0
  for r in "${rows[@]}"; do
    case "$r" in *"ref_rc=0"*) ;; *) echo "struct-diff: FAIL - reference side broken: $r"; fails=1 ;; esac
  done
  if [ $fails -ne 0 ]; then
    echo "struct-diff: RESULT=FAIL (reference side)"
    exit 1
  fi
  echo "struct-diff: RESULT=PASS (reference side; self side verified via QEMU guest gate)"
  exit 0
fi

# gate mode: every divergence must be listed in ddc-known-gaps.txt
fails=0
for r in "${rows[@]}"; do
  if [[ "$r" == *"DIVERGE"* ]]; then
    name="${r%%:*}"
    if ! grep -q "^$name\b" "$GAPS" 2>/dev/null; then
      echo "struct-diff: FAIL - unlisted divergence: $r"
      fails=1
    fi
  fi
done
if [ $fails -ne 0 ]; then
  echo "struct-diff: RESULT=FAIL (unlisted divergence)"
  exit 1
fi
echo "struct-diff: RESULT=PASS (all divergences listed in $GAPS)"
