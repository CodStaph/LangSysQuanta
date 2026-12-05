// Positive, G4-6: for over a Slice iterable (Iterator protocol).
fn count(argv: Slice[Str]) -> Int {
    let total = 0;
    for a in argv {
        total = total + a.len;
    }
    return total;
}
fn main(argv: Slice[Str]) -> Int {
    if count(argv) < 0 { return 1; }
    return 7;
}
