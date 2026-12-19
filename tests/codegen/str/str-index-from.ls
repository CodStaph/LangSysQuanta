// str-index-from.ls — Str.index_from substring search (E8 positive)
// Exit codes: 0=ok, 2=wrong hit, 3=wrong second hit, 4=abs face
fn main() -> Int {
    let s: Str = "alpha,beta,gamma";
    if s.index_from(",", 0) != 5 { return 2; }
    if s.index_from(",", 6) != 10 { return 3; }
    // past the last comma: absent -> -1
    if s.index_from(",", 11) != -1 { return 4; }
    if s.index_from("beta", 0) != 6 { return 2; }
    return 0;
}
