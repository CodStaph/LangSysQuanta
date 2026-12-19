// ctrl-break-outside.ls — break outside loop (E5 negative)
// EXPECT: E-LS-UNBOUND (break outside loop - unknown name `break`)
fn main() -> Int {
    break;
    return 0;
}
