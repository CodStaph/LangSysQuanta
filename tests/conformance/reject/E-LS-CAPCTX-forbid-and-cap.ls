// EXPECT: E-LS-CAPCTX
// Negative, C-1: a module cannot both forbid and declare Unsafe.
#[forbid(unsafe)]
#[cap(Unsafe)]
module m.n;
fn f() -> Int { return 0; }
