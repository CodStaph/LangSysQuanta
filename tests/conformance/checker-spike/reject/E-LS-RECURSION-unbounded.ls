// EXPECT: E-LS-RECURSION
// Negative: self-recursion without #[recursion(bound = N)].
fn spin(n: Int) -> Int {
    return spin(n);
}
