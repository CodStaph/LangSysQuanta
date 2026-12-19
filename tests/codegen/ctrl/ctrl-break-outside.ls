// ctrl-break-outside.ls — break outside loop (E5 negative)
// EXPECT: E-LS-TYPE (break outside loop)
fn main() -> Int {
    break;
    return 0;
}
