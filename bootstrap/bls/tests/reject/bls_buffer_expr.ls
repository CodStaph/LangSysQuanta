// EXPECT: E-LS-UNSUPPORTED
// B-LS B1: Buffer[T] expression entry is recognized but not implemented.
fn main() -> Int {
    Buffer.new[Int](1, 0);
    return 0;
}
