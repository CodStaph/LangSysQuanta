// str-notequal.ls — string != comparison (E1 positive)
// Exit codes: 0=correct, 1=wrong
fn main() -> Int {
    let a: Str = "foo";
    let b: Str = "bar";
    if a != b { return 0; }
    return 1;
}
