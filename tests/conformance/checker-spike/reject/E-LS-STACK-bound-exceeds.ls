// EXPECT: E-LS-STACK
// Negative: 64 frames x 128 B = 8 KiB equals the whole static stack budget.
#[recursion(bound = 64)]
fn spin(n: Int) -> Int {
    return spin(n - 1);
}
