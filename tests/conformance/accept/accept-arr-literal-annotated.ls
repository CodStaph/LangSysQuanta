// accept-arr-literal-annotated.ls — the annotated array-literal face
// (E9-fix): `let p: Array[Int, N] = [e0, ..., eN-1];` infers
// Array[T, N] (N rides the literal's element count), unifies with the
// annotation, and the const-index reads sit inside the static bounds
// face. The misfixed predecessor rejected this shape with
// "initializer `Int`" (the conv layer collapsed the literal).
fn main() -> Int {
    let p: Array[Int, 4] = [1, 2, 3, 4];
    if p[0] != 1 { return 2; }
    if p[3] != 4 { return 3; }
    let sum: Int = p[0] + p[1] + p[2] + p[3];
    if sum != 10 { return 4; }
    return 0;
}
