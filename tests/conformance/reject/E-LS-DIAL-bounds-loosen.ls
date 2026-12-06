// EXPECT: E-LS-DIAL
// Negative, C-1: a child module turns bounds(off) on under a safe parent.
module a;
#[bounds(off)]
module a.b;
fn f() -> Int { return 0; }
