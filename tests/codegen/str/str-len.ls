// str-len.ls — Str.len() codegen (E1 positive)
// Exit codes: 0=ok, 2=bad length
fn main() -> Int {
    let s: Str = "hello";
    let n: Int = s.len();
    if n != 5 { return 2; }
    return 0;
}
