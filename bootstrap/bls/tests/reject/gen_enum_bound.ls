// EXPECT: E-LS-UNSUPPORTED
// B4: bounds on generic enum parameters are not implemented.
enum Box[T: Ord] { Box(T), Empty }
fn main() -> Int { return 0; }
