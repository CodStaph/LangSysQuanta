// EXPECT: E-LS-UNKNOWN-FIELD
// Negative: unknown struct field access.
struct Point { x: Int, y: Int }
fn f(p: Point) -> Int {
    return p.bogus;
}
