// EXPECT: E-LS-ARITY
// Negative: call with wrong argument count.
fn one(a: Int) -> Int { return a; }
fn f() -> Int {
    return one(1, 2);
}
