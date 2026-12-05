// EXPECT: E-LS-UNKNOWN-FIELD
// Negative (slab pilot twin): typo in a Slab field access.
struct Slab { used: Int, free: Int }
fn f(s: Slab) -> Int {
    return s.uesd;
}
