// EXPECT: E-LS-STACK
// Negative: agent profile annotated recursion whose self-call is
// unconditional (a statement-level call, not under a guard) — any
// finite #[stack(n)] bound is exceeded (UB-13; REQ-015/REQ-106, S1-1).
profile agent;

#[stack(64)]
fn spin() -> Int {
    spin()
}

fn main() -> Int {
    spin()
}
