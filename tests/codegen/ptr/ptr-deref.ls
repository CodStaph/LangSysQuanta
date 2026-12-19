// ptr-deref.ls — pointer dereference in unsafe (E2 positive)
// Exit codes: 0=ok, 2=bad deref
fn main(cap: Cap[Unsafe]) -> Int {
    let p: rawptr[Int] = 0;
    let v: Int = 0;
    unsafe { v = *p; }
    if v != 0 { return 2; }
    return 0;
}
