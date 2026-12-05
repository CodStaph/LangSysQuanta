// EXPECT: E-LS-DIAL
// Negative: #[bounds(off)] requires a requires/ensures contract.
#[bounds(off)]
fn fast(p: Slice[U8]) {
    return;
}
