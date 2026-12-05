// Positive: generic function with a known trait bound.
fn first[A: Ord](a: A, b: A) -> A {
    return a;
}
fn f(n: Int) -> Int {
    let x = first(n, n);
    return x;
}
