// EXPECT: E-LS-STATIC
// Negative: top-level static mut is rejected (kernel profile).
static mut COUNTER: Int = 0;
fn f() -> Int {
    return 0;
}
