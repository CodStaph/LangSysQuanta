// EXPECT: E-LS-TRAIT
// Negative: unknown trait bound on a generic parameter.
fn first[A: Bogus](x: A) -> A {
    return x;
}
