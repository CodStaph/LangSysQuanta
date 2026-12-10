// Positive: host-ABI table call — extern declarations bind to the
// interpreter's built-in host table and calls go through it (SD3, 08 §1
// P-A; REQ-013 boundary-inner twin of E-LS-ABI-unknown-abi.ls and
// E-LS-ABI-binding-mismatch.ls). Body shape is arithmetic-only by
// design: the F0 reference interpreter has no value semantics for
// inline if-else expressions (a pre-existing gap, kept out of the
// corpus so the file stays inside the DoD7 agree face).
extern "host" fn host_puts(msg: Str);
extern "host" fn host_add(a: Int, b: Int) -> Int;

fn main() -> Int {
    host_puts("host-abi pilot: table call ok");
    let sum = host_add(20, 22);
    sum
}
