// EXPECT: E-LS-DUP
// Negative: duplicate function definition.
fn f() -> Int { return 1; }
fn f() -> Int { return 2; }
