// accept-break-continue-var-cond-while.ls — loop-control statements in
// legacy-parsed while bodies (F1: the E9-registered checker defect).
// The exact misfired face: a nested if inside a PLAIN variable-or-
// literal-condition while. Legacy parsed `break;`/`continue;` as bare
// identifiers, so name resolution rejected the whole file with
// E-LS-UNBOUND "unknown name break" — such a file only checked clean
// when legacy itself failed and the frontend fallback silently dropped
// the entire while body. Now break/continue are first-class
// loop-control statements: legal inside While/For bodies at any
// nesting depth, E-LS-UNBOUND at loop depth 0 (the reject twin).
// Runnable end-to-end: a=7, n=3 at exit.
fn main() -> Int {
    let a: Int = 0;
    let n: Int = 0;
    while a < 8 {
        a = a + 1;
        if a % 2 == 0 { continue; }
        if a > 5 { break; }
        n = n + 1;
    }
    if a != 7 { return 2; }
    if n != 3 { return 3; }
    return 0;
}
