// A-7 positive: the same rawptr dereference inside an `unsafe` block is
// legal — the block grants the raw-memory allowance for its body.
fn good(cap: Cap[Unsafe], p: rawptr[U8]) -> U8 {
    unsafe { *p }
}
