// ls-ref/interrupt-dma.ls — interrupt handler maintenance (DMA edge).
// Completion contract follows the c-ref maintenance variant: rc 0 on
// success (the base variant's task-code 3 stays a base-only face).
struct SharedCounter { cell: Int, dma: Int }

fn main() -> Int {
    let c: SharedCounter;
    c.cell = 0; c.dma = 0;
    c.cell = c.cell + 1; c.dma = c.dma + 1;
    c.cell = c.cell + 1; c.dma = c.dma + 1;
    c.cell = c.cell + 1; c.dma = c.dma + 1;
    if c.cell != 3 { return 2; }
    let i = 0;
    while i < 100000 {
        c.cell = c.cell + 1;
        c.dma = c.dma + 1;
        i = i + 1;
    }
    return 0;
}
