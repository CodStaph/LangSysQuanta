// arr-annotated.ls — the annotated array-literal face end-to-end
// (E9-fix): the checker now unifies `Array[Int, 4]` with the literal's
// inference, and the E9 codegen emits the heap block carried by a
// pointer local — verify through clang -O2 + run.
// Exit codes: 0=ok, 2=bad read, 3=bad write
fn main() -> Int {
    let p: Array[Int, 4] = [10, 20, 30, 40];
    if p[0] != 10 || p[3] != 40 { return 2; }
    p[1] = 21;
    p[2] = p[2] + 1;
    if p[1] != 21 || p[2] != 31 { return 3; }
    return 0;
}
