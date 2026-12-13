// ls-fuzz generated corpus (seed 20261213, case 31) - DO NOT EDIT.
// The unsafe/provenance face: raw derefs, unsafe density, trusted
// annotations. Deterministic generation (fixed seed).
fn load(p: rawptr[Int]) -> Int {
    *p
}
