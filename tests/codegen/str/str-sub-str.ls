// str-sub-str.ls — Str.sub_str substring extraction (E8 positive)
// Exit codes: 0=ok, 2=wrong slice, 3=identity, 4=empty
fn main() -> Int {
    let s: Str = "hello";
    if s.sub_str(1, 3) != "ell" { return 2; }
    if s.sub_str(0, 5) != s { return 3; }
    if s.sub_str(4, 1) != "o" { return 2; }
    // zero-length slice: the empty string
    if s.sub_str(2, 0) != "" { return 4; }
    return 0;
}
