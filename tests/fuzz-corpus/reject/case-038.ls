// ls-fuzz generated corpus (seed 20261213, case 38) - DO NOT EDIT.
// The unsafe/provenance face: raw derefs, unsafe density, trusted
// annotations. Deterministic generation (fixed seed).
fn arith(cap: Cap[Unsafe], p: rawptr[U32], k: Int) -> Int {
    unsafe {
        let q = p + k;
        *q
    }
}
