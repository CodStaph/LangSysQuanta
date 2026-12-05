// EXPECT: E-LS-COMPTIME
// Negative: comptime block referencing a runtime value.
fn f(n: Int) -> Int {
    comptime { n; }
    return 0;
}
