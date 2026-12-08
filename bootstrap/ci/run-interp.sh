#!/usr/bin/env bash
# B-LS interpreter tests (seed --run). Runs on Linux and Windows/MSYS.
# SD1 (F1): the check() table below used to live inline; it is now data in
# bootstrap/ci/assertions.tsv, group "interp" (19 rc+stdout checks, argv and
# dynpath variants, the copy.ls delete/re-create/file_eq cycle and the two
# inline diagnostic fixtures with their compile-reject greps).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

# S3-1: build.sh's selfhost main path does not build the seed; the
# interpreter role below still needs it (test infrastructure, not a build
# path), so make sure the seed binary exists.
bash ./bootstrap/ci/ensure-seed.sh

SEED="./bootstrap/seed/seed"
[ -x "$SEED" ] || SEED="./bootstrap/seed/seed.exe"

bash ./bootstrap/ci/assert-run.sh --group interp --map "./bootstrap/seed/seed=$SEED"

echo "interp: all B-LS tests passed"
