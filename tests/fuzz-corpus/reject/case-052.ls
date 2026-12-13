// ls-fuzz generated corpus (seed 20261213, case 52) - DO NOT EDIT.
// The unsafe/provenance face: raw derefs, unsafe density, trusted
// annotations. Deterministic generation (fixed seed).
fn bad(cap: Cap[Unsafe], v: U8) -> U8 {
    unsafe { *v }
}
