// EXPECT: E-LS-REGION
// Negative: nested region shadows an active region name.
fn f() -> Int {
    region A {
        region A {
            let x: Int = 1;
        }
    }
    return 0;
}
