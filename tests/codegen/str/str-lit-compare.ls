// str-lit-compare.ls — string literal + comparison (E1 positive)
// Exit codes: 0=match, 1=mismatch
fn main() -> Int {
    let a: Str = "hello";
    let b: Str = "hello";
    if a == b { return 0; }
    return 1;
}
