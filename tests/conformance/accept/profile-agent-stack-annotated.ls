// Positive: agent profile recursion under a terminating guard with a
// declared #[stack(n)] bound — depth is bounded, the checked face
// accepts (UB-13; REQ-015/REQ-106, S1-1).
profile agent;

#[stack(64)]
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
