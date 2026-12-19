// arr-literal.ls — array literal [a, b, c] codegen (E4 positive)
// Exit codes: 0=ok, 2=bad value
fn main() -> Int {
    let a = [1, 2, 3];
    if a[0] != 1 || a[1] != 2 || a[2] != 3 { return 2; }
    return 0;
}
