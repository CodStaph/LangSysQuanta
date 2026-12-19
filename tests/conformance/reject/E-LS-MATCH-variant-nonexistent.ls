// match-variant-nonexistent.ls — match on non-existent variant (E-Variant negative)
// EXPECT: E-LS-MATCH (non-exhaustive or unknown variant)
enum Color { Red, Green }
fn pick(c: Color) -> Int {
    match c {
        Color.Red => 1,
        Color.Blue => 2,
    }
}
fn main() -> Int {
    return pick(Color.Red());
}
