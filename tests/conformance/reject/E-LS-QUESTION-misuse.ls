// EXPECT: E-LS-QUESTION
// Negative: `?` on a non-Option/Result value.
fn f() -> Int {
    let x = 5?;
    return 1;
}
