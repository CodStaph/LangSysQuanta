// EXPECT: E-LS-LEAK
// Negative: linear DmaToken dropped via `let _ = t;`.
fn f(t: DmaToken) {
    let _ = t;
}
