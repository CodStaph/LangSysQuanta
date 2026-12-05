// EXPECT: E-LS-FOR
// Negative, G4-6: for iterable must be Range/Slice/Iterator — plain Int is none of them.
fn main(argv: Slice[Str]) -> Int {
    let n = 3;
    for i in n {
        argv.len;
    }
    return 0;
}
