// EXPECT: E-LS-INFER
// Negative: wildcard binding leaves the type unresolved.
fn f() -> Int {
    let x = _;
    return 0;
}
