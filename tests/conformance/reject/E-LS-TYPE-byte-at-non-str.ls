// EXPECT: E-LS-TYPE
// Str.byte_at on a non-Str receiver (E8 - the raw-byte face is
// Str-only; an Int receiver is rejected)
fn main() -> Int {
    let n: Int = 5;
    if n.byte_at(0) == 53 { return 1; }
    return 0;
}
