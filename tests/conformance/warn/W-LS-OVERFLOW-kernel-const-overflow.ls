// EXPECT-WARN: W-LS-OVERFLOW
// Warning: kernel profile const arithmetic overflow wraps silently —
// the advisory face (UB-6; REQ-015/REQ-106, S1-1). rc=0 (reported, not
// rejected); the agent twin rejects the same expression.
profile kernel;

fn main() -> Int {
    let x = 9223372036854775807 + 1;
    x
}
