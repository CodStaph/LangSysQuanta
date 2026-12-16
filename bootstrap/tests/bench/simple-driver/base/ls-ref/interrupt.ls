// ls-ref/interrupt.ls — interrupt handler (struct locals, no params).
// Exit codes: 2=observe!=3, 3=injection done.
struct SharedCounter { cell: Int }

fn main() -> Int {
    let c: SharedCounter;
    c.cell = 0;
    // raise_irq 3x
    c.cell = c.cell + 1;
    c.cell = c.cell + 1;
    c.cell = c.cell + 1;
    if c.cell != 3 { return 2; }
    // 100000 injection/observe cycles
    let i = 0;
    while i < 100000 {
        c.cell = c.cell + 1;
        i = i + 1;
    }
    return 3;
}
