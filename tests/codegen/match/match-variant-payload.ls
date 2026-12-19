// match-variant-payload.ls — match on enum variant with payload (E-Variant positive)
// Exit codes: 0=ok, 2=bad match
enum Shape { Circle, Rect(Int, Int) }
fn area(s: Shape) -> Int {
    match s {
        Shape.Circle => 0,
        Shape.Rect(w, h) => w * h,
    }
}
fn main() -> Int {
    if area(Shape.Circle()) != 0 { return 2; }
    if area(Shape.Rect(3, 4)) != 12 { return 2; }
    return 0;
}
