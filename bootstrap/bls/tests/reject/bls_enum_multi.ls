// EXPECT: E-LS-UNSUPPORTED
// B-LS B4: at most two generic parameters are implemented.
enum Triple[A, B, C] { One(A), Two(B), Three(C) }
fn main() -> Int { return 0; }
