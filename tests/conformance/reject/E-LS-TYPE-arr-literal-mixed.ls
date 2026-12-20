// arr-literal-mixed types must be rejected (E9-fix negative).
// EXPECT: E-LS-TYPE
fn main() -> Int {
    let p: Array[Int, 2] = [1, "a"];
    if p[0] != 1 { return 2; }
    return 0;
}
