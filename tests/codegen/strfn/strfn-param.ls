// strfn-param.ls — struct fn parameter type (E-StrFn positive)
// Exit codes: 0=ok, 2=bad param
struct Point { x: Int, y: Int }
fn sum(p: Point) -> Int {
    p.x + p.y
}
fn main() -> Int {
    let p = Point { x: 3, y: 4 };
    if sum(p) != 7 { return 2; }
    return 0;
}
