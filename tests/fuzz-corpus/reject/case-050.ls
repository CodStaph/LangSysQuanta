// ls-fuzz generated corpus (seed 20261213, case 50) - DO NOT EDIT.
// The unsafe/provenance face: raw derefs, unsafe density, trusted
// annotations. Deterministic generation (fixed seed).
fn load(p: rawptr[U16]) -> U16 {
    *p
}
