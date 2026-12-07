// EXPECT: E-LS-UNSUPPORTED
// B-LS B1: Buffer[T] struct field position is recognized but not implemented.
struct Holder { buf: Buffer[Int] }
fn main() -> Int { return 0; }
