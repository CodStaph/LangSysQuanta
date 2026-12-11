// EXPECT: E-LS-OVERFLOW
// Negative: agent profile statically folds a const arithmetic expression
// that overflows i64 — the agent profile checks overflow (UB-6; REQ-015/
// REQ-106, S1-1 09 plan). Kernel would wrap silently (W-LS-OVERFLOW).
profile agent;

fn main() -> Int {
    let x = 9223372036854775807 + 1;
    x
}
