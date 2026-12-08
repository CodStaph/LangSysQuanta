// EXPECT: E-LS-MATCH
// Negative: match on a declared enum is not exhaustive — `Color.Blue` has
// no arm and there is no wildcard (00 §5.11 rule 1 / REQ-020).
enum Color {
    Red,
    Green,
    Blue,
}

fn pick(c: Color) -> Int {
    match c {
        Color.Red => 1,
        Color.Green => 2,
    }
}

fn main() -> Int {
    pick(Color.Red())
}
