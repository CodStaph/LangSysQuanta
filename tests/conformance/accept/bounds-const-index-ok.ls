// Positive: a const index within the literal length — the static
// bounds face accepts (UB-1 static subset; REQ-014/REQ-101, S1-1).
fn main() -> Int {
    let a: Array[Int, 4] = Array.zeroed();
    a[2]
}
