// S3-5 link-level Safe closure positive: the #[trusted] root's transitive
// callee closure - safe_helper (Safe: no unsafe/Ffi/Asm in the body) and
// unsafe_helper (Unsafe: the surface the closure must justify - the trusted
// root may only reach it via the audited contract). ls audit reports the
// closure with per-function verdicts (trust.md 接口: Safe(P) ⇔ P 无
// unsafe/rawptr/Ffi/Asm ∧ ∀q ∈ Reach(P): Safe(q) ∨ Trusted(q)).
#[trusted(scope = "public-api", assumptions = "audited")]
fn trusted_root(x: Int) -> Int {
    safe_helper(x) + unsafe_helper(x)
}

fn safe_helper(x: Int) -> Int {
    x + 1
}

fn unsafe_helper(x: Int) -> Int {
    unsafe { x }
}
