// EXPECT: E-LS-PROV
// Negative: contract-violating repeated free with the same argument.
fn f(n: Int) {
    free(n);
    free(n);
}
