// EXPECT: E-LS-UNSAFE
// A-7: dereferencing a rawptr outside an `unsafe` block is a raw-memory
// operation in a safe context (00 s4.9: E-LS-UNSAFE).
fn bad(cap: Cap[Unsafe], p: rawptr[U8]) -> U8 {
    *p
}
