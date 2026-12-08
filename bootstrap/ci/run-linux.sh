#!/usr/bin/env bash
# Linux CI: build seed, compile B-LS tests, execute them.
# SD1 (F1): assertions are data now — bootstrap/ci/assertions.tsv, group
# "linux" (16 seed compiles + executed-artifact rc/stdout/copy-file checks,
# same assertion set as the pre-refactor inline form, executed by
# bootstrap/ci/assert-run.sh). This script is the orchestration layer only:
# build, seed bootstrap, the assertion group, and the chained scripts.
set -euo pipefail
trap 'echo "run-linux FAILED at line $LINENO"' ERR
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

./bootstrap/build.sh

# S3-1: build.sh now produces the selfhost compiler chain + src baselines
# only. The 16 bls/tests/* artifacts below are the seed's M0/M1a/M1b
# milestone programs - the seed compiles them here as test infrastructure
# (same as the historical build.sh Linux branch), so every exit-code/stdout
# assertion in the list keeps its original semantics. names_stage has
# narrower surfaces on 4 of these (unicode/match/payload/io), which is
# exactly why they stay on the seed side.
bash ./bootstrap/ci/ensure-seed.sh
SEED_BIN="./bootstrap/seed/seed"
[ -x "$SEED_BIN" ] || SEED_BIN="./bootstrap/seed/seed.exe"

bash ./bootstrap/ci/assert-run.sh --group linux --map "./bootstrap/seed/seed=$SEED_BIN"

echo "bootstrap CI: M0/M1a/M1b + Unicode (UTF-8) OK"
./bootstrap/ci/run-interp.sh
./bootstrap/ci/run-stage1.sh
