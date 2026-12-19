// EXPECT: E-LS-ARITY
// Str.sub_str with one argument (E8 - sub_str(lo, len) is a two-
// parameter face; a single-argument call is rejected)
fn main() -> Int {
    let s: Str = "abc";
    let t: Str = s.sub_str(1);
    if t == "bc" { return 1; }
    return 0;
}
