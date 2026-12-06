// EXPECT: E-LS-TYPE
// Negative, SP7 twin (trigger point corrected 2026-12-06 after the
// scalar-skeleton unify repair): the blinky loop counter is annotated
// `Str` but initialised with an integer.
fn main() -> Int {
    let mut sum: Int = 0;
    let mut i: Str = 0;
    while i < 10 {
        if i % 2 == 0 {
            sum = sum + i
        }
        i = i + 1
    }
    return sum;
}
