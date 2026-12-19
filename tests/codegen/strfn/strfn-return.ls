// strfn-return.ls — struct fn return type (E-StrFn positive)
// Exit codes: 0=ok, 2=bad return
struct Point { x: Int, y: Int }
fn make() -> Point {
    Point { x: 1, y: 2 }
}
fn main() -> Int {
    let p: Point = make();
    if p.x != 1 || p.y != 2 { return 2; }
    return 0;
}
