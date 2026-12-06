// EXPECT: E-LS-CAP
// Negative, C-1: an empty Mmio range (lo > hi) is rejected by module validation.
#[cap(Mmio[0x10..0x0])]
module m.n;
fn f() -> Int { return 0; }
