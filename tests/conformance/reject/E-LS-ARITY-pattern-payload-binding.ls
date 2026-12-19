// EXPECT: E-LS-ARITY
// the pattern must bind exactly the variant's payload slots: Rect
// declares 2, the pattern binds 1 (E7 - parity with the constructor
// face's E-LS-ARITY)
enum Shape { Circle, Rect(Int, Int) }
fn area(s: Shape) -> Int {
    match s {
        Shape.Circle => 0,
        Shape.Rect(w) => w,
    }
}
fn main() -> Int {
    return area(Shape.Circle());
}
