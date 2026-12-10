// EXPECT: E-LS-IRQ
// Negative: ISR declaration face - a `#[irq(level = N)]` handler
// without the `Irq` effect on its signature (00 s4.7 rule 4: Irq
// effects must be on ISR signatures; SD5, 08 s1 pilot two - the
// new E-LS-IRQ site alongside the pre-existing lock-rank site).
#[irq(level = 1)]
fn on_tick(c: shared[Atomic[Int]]) {
    c.fetch_add(1, Order.SeqCst);
}

fn main() -> Int {
    0
}
