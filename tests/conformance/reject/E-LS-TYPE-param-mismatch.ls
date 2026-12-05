// EXPECT: E-LS-TYPE
// Negative: argument type mismatch at call site.
fn add(a: Int) -> Int { return a; }
fn f() -> Int {
    return add("s");
}
