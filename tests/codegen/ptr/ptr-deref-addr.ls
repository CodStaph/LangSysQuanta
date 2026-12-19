// ptr-deref-addr.ls — deref of non-pointer (E2 negative)
// EXPECT: E-LS-TYPE (deref on non-pointer)
fn main() -> Int {
    let v: Int = 42;
    let w: Int = *v;
    return w;
}
