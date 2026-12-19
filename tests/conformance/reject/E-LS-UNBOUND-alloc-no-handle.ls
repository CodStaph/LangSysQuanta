// alloc-no-region.ls — alloc without allocator handle (E3 negative)
// EXPECT: E-LS-UNBOUND (alloc on non-Alloc receiver - unknown function `v.alloc`)
fn main() -> Int {
    let v: Int = 0;
    let p: box[Int] = v.alloc(0);
    return 0;
}
