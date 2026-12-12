// EXPECT-WARN: E-LS-MONO-SIZE
// Warning: a generic function called from more than 12 distinct sites
// — monomorphization volume heuristic (REQ-024, S1-1; Reported severity, W-style warning channel). rc=0
// (reported); v0 counts call sites (type inference resolves the
// instantiation); the fix is dyn / splitting the generic.
fn g[T](x: T) -> T {
    x
}

fn main() -> Int {
    let s = 0;
    s = s + g(1) + g(2) + g(3) + g(4) + g(5);
    s = s + g(6) + g(7) + g(8) + g(9) + g(10);
    s = s + g(11) + g(12) + g(13);
    s
}
