// Warning corpus (dual form): a rawptr deref outside `unsafe` errors with
// E-LS-UNSAFE, and the natural machine fix for it — wrapping the site in
// `unsafe` — is REFUSED by LS-P17; that refusal is reported as
// W-LS-FIXIT-UNSAFE (REQ-039). rc=1 with both codes in the output is the
// expected judgment for this file (the pure rc=0 warning form applies to
// future property-warning W codes).
// EXPECT-WARN: W-LS-FIXIT-UNSAFE
// EXPECT: E-LS-UNSAFE
fn main() -> Int {
    let p: rawptr[Int] = 0 as rawptr[Int];
    *p
}
