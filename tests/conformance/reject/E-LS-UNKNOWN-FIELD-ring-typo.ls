// EXPECT: E-LS-UNKNOWN-FIELD
// Negative (ring-buffer pilot twin): typo in a Ring field access.
struct Ring { buf: Slice[U8], cap: Int, head: Int, count: Int }
fn f(r: Ring) -> Int {
    return r.haed;
}
