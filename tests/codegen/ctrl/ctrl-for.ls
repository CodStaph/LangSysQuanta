// ctrl-for.ls — for loop codegen (E5 positive)
// Exit codes: 0=ok, 2=bad sum
fn main() -> Int {
    let sum: Int = 0;
    for i in 0..10 {
        sum = sum + i;
    }
    if sum != 45 { return 2; }
    return 0;
}
