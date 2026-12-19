// str-int-compare.ls — comparing Str with Int (E1 negative)
// EXPECT: E-LS-TYPE (type mismatch in comparison)
fn main() -> Int {
    let s: Str = "hello";
    let n: Int = 5;
    if s == n { return 0; }
    return 1;
}
