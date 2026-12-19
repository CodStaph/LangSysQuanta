// alloc-no-region.ls — alloc without allocator handle (E3 negative)
// EXPECT: E-LS-TYPE (alloc on non-Alloc receiver)
fn main() -> Int {
    let v: Int = 0;
    let p: box[Int] = v.alloc(0);
    return 0;
}
