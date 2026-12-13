// ls-fuzz generated corpus (seed 20261213, case 32) - DO NOT EDIT.
// The unsafe/provenance face: raw derefs, unsafe density, trusted
// annotations. Deterministic generation (fixed seed).
#[trusted("audit")]
fn trusted_fn(x: Int) -> Int {
    x + 1
}

fn main() -> Int {
    trusted_fn(1)
}
