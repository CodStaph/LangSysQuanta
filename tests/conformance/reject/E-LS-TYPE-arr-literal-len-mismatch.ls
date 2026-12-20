// arr-literal length is part of the type (E9-fix negative): a
// 3-element literal is Array[Int, 3], not Array[Int, 4] — unify
// carries N, so the mismatch is the honest length error (accepting
// it would let the annotation's N=4 bounds face cover a 3-slot
// block).
// EXPECT: E-LS-TYPE
fn main() -> Int {
    let p: Array[Int, 4] = [1, 2, 3];
    if p[0] != 1 { return 2; }
    return 0;
}
