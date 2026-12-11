// EXPECT-WARN: W-LS-STACK
// Warning: agent profile recursion without a declared #[stack(n)]
// bound — the stack bound is not statically decidable, reported
// (UB-13; REQ-015/REQ-106, S1-1). rc=0 (reported, not rejected);
// the annotated+guarded twin accepts.
profile agent;

fn countdown(n: Int) -> Int {
    if (n > 0) {
        countdown(n - 1)
    } else {
        0
    }
}

fn main() -> Int {
    countdown(10)
}
