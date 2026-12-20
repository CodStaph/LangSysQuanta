// ctrl-break-outside.ls — break outside loop (E5 negative)
// EXPECT: E-LS-UNBOUND (break outside a loop; the code is pinned by the
// reject-corpus twin E-LS-UNBOUND-break-outside-loop.ls — the F1 batch
// aligned this stale comment; the actual code has always fired
// E-LS-UNBOUND, not E-LS-TYPE)
fn main() -> Int {
    break;
    return 0;
}
