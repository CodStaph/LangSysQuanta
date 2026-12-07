// EXPECT: E-LS-UNSUPPORTED
// B-LS B1: Buffer[T] nested in Slice is recognized but not implemented.
fn main() -> Int {
    let s: Slice[Buffer[Int]] = 0;
    return 0;
}
