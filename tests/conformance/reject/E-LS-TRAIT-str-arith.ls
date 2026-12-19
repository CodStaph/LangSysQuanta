// str-arith.ls — arithmetic on Str (E1 negative)
// EXPECT: E-LS-TYPE (unsupported str op)
fn main() -> Int {
    let a: Str = "hello";
    let b: Str = "world";
    let c: Int = a + b;
    return c;
}
