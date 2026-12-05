// EXPECT: E-LS-TYPE
// Negative (quickstart twin): blinky shape, sum bound to a string.
fn main() -> Int {
    let mut sum: Int = 0;
    let mut i = 0;
    while i < 10 {
        if i % 2 == 0 {
            sum = sum + "x"
        }
        i = i + 1
    }
    return sum;
}
