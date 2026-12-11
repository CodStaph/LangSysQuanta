// Positive: a #[trusted(...)]-annotated function verified against a
// trusted.lock whose content_hash matches the source (trust.md ﾧ1
// failure-closed face: matching entry => trusted, Safe holds).
#[trusted(scope = "public-api", assumptions = "audited wrapper")]
fn wrapper(p: rawptr[U8]) -> U8 {
    unsafe { *p }
}

fn main() -> Int {
    0
}
