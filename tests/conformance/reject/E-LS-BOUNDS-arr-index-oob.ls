// arr-index-oob.ls — array index out of bounds (E4 negative)
// EXPECT: E-LS-TYPE (index out of bounds)
fn main() -> Int {
    let a: Array[Int, 3] = [1, 2, 3];
    let v: Int = a[5];
    return v;
}
