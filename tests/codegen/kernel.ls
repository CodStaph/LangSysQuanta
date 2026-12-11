// tests/codegen/kernel.ls - S2-3: the QEMU kernel face test - an ISR
// (the irq stone's shape) + a scheduler loop (the scheduler stone's
// shape) over shared atomic cells. The ISR mutates the cell through
// the raise_irq dispatch; the main loop observes the mutation.

#[irq(level = 1)]
fn on_tick(c: shared[Atomic[Int]]) eff(Irq) {
    c.fetch_add(1, Order.SeqCst);
}

fn main() -> Int {
    let c = Atomic.new(0);
    // two injections: the ISR runs twice, c: 0 -> 2
    raise_irq(1, c);
    raise_irq(1, c);
    // the scheduler loop's done counter (the scheduler stone's shape)
    let v = c.load(Order.SeqCst);
    v
}
