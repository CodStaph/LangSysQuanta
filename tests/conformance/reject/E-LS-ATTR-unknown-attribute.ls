// EXPECT: E-LS-ATTR
// Negative: unknown attribute — `#[derive(Debug)]` is outside the closed
// builtin_attr set (00 §5.10 / EBNF L172-177; AI-generated code carries
// Rust-style attrs like this constantly, REQ-033).
#[derive(Debug)]
struct Point {
    x: Int,
    y: Int,
}

fn main() -> Int {
    let p = Point { x: 1, y: 2 };
    p.x + p.y
}
