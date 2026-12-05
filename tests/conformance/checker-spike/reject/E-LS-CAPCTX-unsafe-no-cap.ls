// EXPECT: E-LS-CAPCTX
// Negative: unsafe block outside a Cap[Unsafe] context (no module cap).
fn f() {
    unsafe { let x: Int = 1; }
}
