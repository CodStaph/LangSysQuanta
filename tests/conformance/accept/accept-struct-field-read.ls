// Positive: legal struct field reads on a known struct.
struct Point { x: Int, y: Int }
fn f(p: Point) -> Int {
    return p.x + p.y;
}
