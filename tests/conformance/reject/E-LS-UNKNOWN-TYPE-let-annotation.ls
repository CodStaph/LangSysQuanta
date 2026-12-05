// EXPECT: E-LS-UNKNOWN-TYPE
// Negative: unknown type in let annotation (non-literal initializer).
fn f(n: Int) -> Int {
    let v: Bogus = n;
    return 0;
}
