// EXPECT: E-LS-TRUST
// Negative: a #[trusted(...)]-annotated function with a STALE
// trusted.lock (content_hash does not match the source) - the
// failure-closed face rejects (trust.md ﾧ1; REQ-027, S1-2).
#[trusted(scope = "public-api", assumptions = "audited wrapper")]
fn wrapper(p: rawptr[U8]) -> U8 {
    unsafe { *p }
}

fn main() -> Int {
    0
}
