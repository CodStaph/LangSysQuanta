// EXPECT: E-LS-TYPE
// Negative: let annotation Int vs string initializer.
fn f() -> Int {
    let x: Int = "s";
    return 0;
}
