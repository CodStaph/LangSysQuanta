// ls-ref/interrupt-dma.ls — interrupt handler maintenance (DMA edge).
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
    return 3;
}
