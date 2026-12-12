#!/usr/bin/env bash
# checker-spike CI job body (step-annotated; see .github/workflows/bootstrap.yml).
# Each step runs and aborts on first failure; the workflow echoes the tail
# as ::error:: annotations (job logs need admin rights to read otherwise).
set -e
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/views
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/recursion
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/accept
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/reject
python3 tests/syntax/run.py
python3 tests/syntax/gbnf_diff.py
python3 tools/doc-lint --strict
python3 tools/diag-extract --selfcheck
python3 tools/freeze-hash --check
python3 tools/grammar-coverage
cargo fmt --manifest-path tools/ls-sem/Cargo.toml -- --check
cargo test --quiet --manifest-path tools/ls-sem/Cargo.toml
cargo run --quiet --manifest-path tools/ls-sem/Cargo.toml -- selftest
cargo run --quiet --manifest-path tools/ls-sem/Cargo.toml -- demo
cargo run --quiet --manifest-path tools/ls-sem/Cargo.toml -- targets
cargo run --quiet --manifest-path tools/ls-sem/Cargo.toml -- abi x86_64-unknown-linux-gnu char
cargo run --quiet --manifest-path tools/ls-sem/Cargo.toml -- caps
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/slab
python3 tools/conformance-run
python3 tools/req-registry --check
python3 tools/dag-check
python3 tools/sec-audit
python3 tools/g0-scan
python3 tools/red-timing
python3 tools/corpus-coverage
bash tools/install-hooks.sh --check
echo "checker-spike CI: ALL GREEN"
