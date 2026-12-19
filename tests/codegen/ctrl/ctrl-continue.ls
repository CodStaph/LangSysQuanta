// ctrl-continue.ls — continue in loop codegen (E5 positive)
// Exit codes: 0=ok, 2=bad continue
fn main() -> Int {
    let sum: Int = 0;
    for i in 0..10 {
        if i == 5 { continue; }
        sum = sum + i;
    }
    if sum != 40 { return 2; }
    return 0;
}
