// Positive: a generic function with few call sites — monomorphization
// volume within budget (REQ-024, S1-1).
fn g[T](x: T) -> T {
    x
}

fn main() -> Int {
    let a = g(1);
    let b = g(2);
    let c = g(3);
    a + b + c
}
