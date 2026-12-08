// Positive: attributes from the closed builtin_attr set are accepted
// (REQ-033 boundary-inner twin of E-LS-ATTR-unknown-attribute.ls).
// Body shape is arithmetic-only by design: the F0 reference interpreter
// has no value semantics for inline if-else expressions (a pre-existing
// gap surfaced by this batch, kept out of the corpus so the file stays
// inside the DoD7 agree face).
#[repr(C)]
struct Reg {
    enable: Int,
    mode: Int,
}

#[no_mangle]
fn tri(n: Int) -> Int {
    n * (n + 1) / 2
}

fn main() -> Int {
    let r = Reg { enable: 1, mode: 2 };
    r.enable + r.mode + tri(3)
}
