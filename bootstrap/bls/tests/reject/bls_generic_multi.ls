// EXPECT: E-LS-UNSUPPORTED
// B-LS B4: at most two generic parameters are implemented.
fn pick[A, B, C](a: A, b: B, c: C) -> A { return a; }
fn main() -> Int { return 0; }
