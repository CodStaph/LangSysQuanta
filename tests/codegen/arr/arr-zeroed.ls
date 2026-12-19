// arr-zeroed.ls — Array.zeroed(n) codegen (E4 positive)
// Exit codes: 0=ok, 2=alloc fail
fn main() -> Int {
    let a: Array[Int, 4] = Array.zeroed(4);
    if a[0] != 0 { return 2; }
    return 0;
}
