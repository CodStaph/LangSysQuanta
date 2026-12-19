// str-byte-at.ls — Str.byte_at raw byte access (E8 positive)
// Exit codes: 0=ok, 2=wrong byte
fn main() -> Int {
    let s: Str = "AB";
    if s.byte_at(0) != 65 { return 2; }
    if s.byte_at(1) != 66 { return 2; }
    // equal-work scan: accumulate every byte with len() as the bound
    let i: Int = 0;
    let acc: Int = 0;
    while i < s.len() {
        acc = acc + s.byte_at(i);
        i = i + 1;
    }
    if acc != 131 { return 2; }
    return 0;
}
