// match-variant.ls — match on enum variant patterns (E-Variant positive)
// Exit codes: 0=ok, 2=bad match
enum Color { Red, Green, Blue }
fn pick(c: Color) -> Int {
    match c {
        Color.Red => 1,
        Color.Green => 2,
        Color.Blue => 3,
    }
}
fn main() -> Int {
    if pick(Color.Red()) != 1 { return 2; }
    if pick(Color.Green()) != 2 { return 2; }
    if pick(Color.Blue()) != 3 { return 2; }
    return 0;
}
