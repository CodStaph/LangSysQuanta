// match-payload-lit-subpattern.ls - literal payload sub-pattern joins the arm guard (E7 positive)
// Exit codes: 0=ok, 2=bad match
enum Irq { Off, On(Int) }
fn hot(i: Irq) -> Int {
    match i {
        Irq.Off => 0,
        Irq.On(3) => 33,
        Irq.On(l) => l,
    }
}
fn main() -> Int {
    if hot(Irq.Off()) != 0 { return 2; }
    if hot(Irq.On(3)) != 33 { return 2; }
    if hot(Irq.On(5)) != 5 { return 2; }
    return 0;
}
