// Positive: comptime block with constant expressions only.
fn f(n: Int) -> Int {
    comptime { 2 + 3; }
    comptime { 1 == 1; }
    return n;
}
