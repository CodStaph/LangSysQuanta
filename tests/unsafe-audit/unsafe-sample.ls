// S4-10 negative corpus: an unsafe block with a raw dereference -
// the audit must verdict UNSAFE-SURFACE (deref-read).
fn read_raw(p: rawptr[U8]) -> U8 {
    unsafe { *p }
}
