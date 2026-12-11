// EXPECT: E-LS-BOUNDS
// Negative: a const index out of bounds for a literal-length array
// (static subset of UB-1: literal bounds; REQ-014/REQ-101, S1-1).
fn main() -> Int {
    let a: Array[Int, 4] = Array.zeroed();
    a[9]
}
