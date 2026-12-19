// ptr-addr.ls — address-of + deref (E2 positive)
// Exit codes: 0=ok, 2=bad addr
fn main() -> Int {
    let v: Int = 42;
    let p: rawptr[Int] = unsafe { &v };
    if unsafe { *p } != 42 { return 2; }
    return 0;
}
