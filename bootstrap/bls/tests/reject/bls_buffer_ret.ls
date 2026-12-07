// EXPECT: E-LS-UNSUPPORTED
// B-LS B1: Buffer[T] in return/parameter position is recognized but not implemented.
fn make(b: Buffer[Int]) -> Buffer[Int] { return b; }
fn main() -> Int { return 0; }
