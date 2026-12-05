// EXPECT: E-LS-PROFILE
// Negative: #[boundary] trampoline takes a region-bound ref parameter.
#[boundary]
fn sink(r: ref[Int]) {
    return;
}
