// arr-index-oob.ls — array index out of bounds (E4 negative)
// EXPECT: E-LS-BOUNDS (restored by the E9-fix: the annotated literal
// now unifies with Array[Int, 3], so the static bounds face fires —
// the earlier EXPECT: E-LS-TYPE was the annotation misfire itself)
fn main() -> Int {
    let a: Array[Int, 3] = [1, 2, 3];
    let v: Int = a[5];
    return v;
}
