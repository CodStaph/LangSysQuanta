// EXPECT: E-LS-UNKNOWN-TYPE
// Negative (kernel-types pilot twin): typo in a registered kernel type.
fn f(n: Int) -> Int {
    let d: I2cDevi = n;
    return 0;
}
