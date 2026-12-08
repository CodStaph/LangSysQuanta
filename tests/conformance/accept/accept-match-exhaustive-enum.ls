// Positive: exhaustive match over a declared enum, written arm-per-variant
// (REQ-020 boundary-inner twin of E-LS-MATCH-non-exhaustive-enum.ls).
enum Color {
    Red,
    Green,
    Blue,
}

fn pick(c: Color) -> Int {
    match c {
        Color.Red => 1,
        Color.Green => 2,
        Color.Blue => 3,
    }
}

fn main() -> Int {
    pick(Color.Green()) + pick(Color.Blue())
}
