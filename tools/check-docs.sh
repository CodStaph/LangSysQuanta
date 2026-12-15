#!/usr/bin/env bash
# tools/check-docs.sh — local documentation gate.
#
# Mirrors the CI doc-lint step and adds the local-only golden diff:
#   - spec/diagnostics.md must be in sync with 00 §6.4
#     (this comparison cannot run in CI because 00 is not published;
#      tools/diag-extract --check exits 0 with INFO when 00 is absent)
# Ten gates since TM-0 (2026-11-28): corpus-coverage joins as gate 10
# (spec/test-matrix.md D-TM-1, dual-example assertion).
# Eleven gates since the anchor round (2026-11-28, AGENTS v1.6):
# surface-coverage joins as gate 11 (C: full tracked .ls corpus within the
# frozen EBNF surface; shrink-only triage baseline inside the tool).
# Fourteen gates since S4-1 (2026-12-14): bindgen-corpus (12), abi-freeze (13),
# backend-verify (14) - the C interop face (12 plan S4-1).
# Fifteen gates since S4-2 (2026-12-14): hosted-check (15) - the hosted
# runtime + libc shim face (12 plan S4-2).
# Sixteen gates since S4-3 (2026-12-14): pack-corpus (16) - the package
# manager face (12 plan S4-3).
# Seventeen gates since S4-4 (2026-12-14): dbg-corpus (17) - the LSP +
# debugger face (12 plan S4-4).
# Eighteen gates since S4-5 (2026-12-14): bench-corpus (18) - the
# systems benchmark corpus (12 plan S4-5).
# Nineteen gates since S4-6 (2026-12-14): fixit-corpus (19) - the AI
# repair closed loop (12 plan S4-6).
# Twenty gates since S4-7 (2026-12-14): eval-corpus (20) - the four-arm
# evaluation protocol (12 plan S4-7).
# Twenty-one gates since S4-8 (2026-12-14): semgen-corpus (21) - the
# semantic layer generalization (12 plan S4-8).
# Twenty-two gates since S4-9 (2026-12-14): build-system (22) - the
# build system + CI matrix (12 plan S4-9).
# Twenty-three gates since S4-10 (2026-12-14): unsafe-audit (23) - the
# unsafe audit tool (12 plan S4-10).
# Twenty-four gates since S4-11 (2026-12-14): bilingual-check (24) - the
# bilingual terminology consistency (12 plan S4-11).
# Twenty-five gates since S4-14 (2026-12-14): contract-prop (25) - the
# contract property tests (12 plan S4-14).
# Twenty-six gates since S4-15 (2026-12-14): theorem-check (26) - the
# CoreLang theorem machine-check recipe (12 plan S4-15).
# Twenty-seven gates since S4-16 (2026-12-14): orphan-gate (27) - the
# LS-24 / #[orphan] trigger gate (12 plan S4-16).
# Twenty-eight gates since S4-17 (2026-12-14): hil-check (28) - the
# real-board preparation face (12 plan S4-17).
# Twenty-nine gates since S4-18 (2026-12-14): fixit-rate (29) - the DoD4
# machine-applicable measure (face A >= 0.5; the vocabulary extension).
#
# Usage: bash tools/check-docs.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python tools/doc-lint --strict
python tools/diag-extract --check
python tools/freeze-hash --check
python tools/grammar-coverage
python tools/req-registry --check
python tools/dag-check
python tools/sec-audit
python tools/g0-scan
python tools/red-timing
python tools/corpus-coverage
python tools/surface-coverage
python tools/bindgen-corpus
python tools/abi-freeze
python tools/backend-verify
python tools/hosted-check
python tools/pack-corpus
python tools/dbg-corpus
python tools/bench-corpus
python tools/fixit-corpus
python tools/eval-corpus
python tools/semgen-corpus
python tools/build-system
python tools/unsafe-audit selftest
python tools/bilingual-check
python tools/contract-prop selftest
python tools/theorem-check selftest
python tools/orphan-gate selftest
python tools/hil-check selftest
python tools/fixit-rate
