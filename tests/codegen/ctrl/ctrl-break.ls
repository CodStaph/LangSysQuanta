// ctrl-break.ls — break in loop codegen (E5 positive)
// Exit codes: 0=ok, 2=bad break
fn main() -> Int {
    let sum: Int = 0;
    for i in 0..10 {
        if i == 5 { break; }
        sum = sum + i;
    }
    if sum != 10 { return 2; }
    return 0;
}
