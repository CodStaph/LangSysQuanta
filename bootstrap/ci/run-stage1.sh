# M1c: stage1 compiles hello.ls.
# SD1 (F1): every interpreted-half and compiled-half assertion now lives in
# bootstrap/ci/assertions.tsv — groups "s1i" (interpreted: compile+nonempty,
# the readelf EXEC check as a byte-level elf_exec entry, all reject/diagnostic
# greps, interpreted determinism), "s1c" (compiled stage1 Linux-only batch,
# the case-table exit codes, self-host determinism and the fixed point) and
# "s1m" (the main-path re-verification after the second build). This script
# keeps the orchestration: build, seed bootstrap, group sequencing, the
# second-build selfhost main-path check and the DDC gate.
set -euo pipefail
trap 'if [ -o errexit ]; then echo "run-stage1 FAILED at line $LINENO"; fi' ERR
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

./bootstrap/build.sh

# S3-1: the selfhost main path in build.sh no longer builds the seed; the
# interpreted half below still needs the `seed --run` interpreter (test
# infrastructure, not a build path), so make sure the seed binary exists.
bash ./bootstrap/ci/ensure-seed.sh

SEED="./bootstrap/seed/seed"
[ -x "$SEED" ] || SEED="./bootstrap/seed/seed.exe"

# 1) interpreted stage1 half (works on Windows and Linux)
bash ./bootstrap/ci/assert-run.sh --group s1i --map "./bootstrap/seed/seed=$SEED"

# 2) compiled stage1 (Linux only)
if [ "$(uname -s)" = "Linux" ]; then
  bash ./bootstrap/ci/assert-run.sh --group s1c

  # S3-1 deseeding machine assertion: build/stage2_self now exists, so a
  # second build.sh invocation must take the selfhost main path (no seed and
  # no C compiler in the compiler chain). The per-artifact check of the
  # main-path product is assertion group s1m (calc compile + run right
  # after this grep).
  bash ./bootstrap/build.sh > /tmp/build_second.log 2>&1
  grep -q 'selfhost: main path' /tmp/build_second.log
  bash ./bootstrap/ci/assert-run.sh --group s1m

  # S3-4: self-compiled compiler differential — compile AND execute the whole
  # compiled corpus with the SELF-built compiler (build/stage2_self) and
  # require the same behavior as the seed-built reference (build/stage1-seed).
  # GATE mode: divergences must exactly match bootstrap/ci/ddc-known-gaps.txt
  # (unknown FAIL; stale-after-fix FAIL, forcing list cleanup).
  DDC_SELF_DIFF_MODE="${DDC_SELF_DIFF_MODE:-gate}" bash bootstrap/ci/ddc.sh self-diff
else
  echo "SKIP compiled stage1 execution on $(uname -s)"
fi
