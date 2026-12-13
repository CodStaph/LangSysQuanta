// EXPECT: E-LS-RACE
// S3-3 Irq-domain negative (H-LS-16): the ISR (irq domain) stores into
// a shared NON-ATOMIC cell - a cross-domain conflict (the thread's
// later plain read vs. the ISR's plain write) that R6 rejects at the
// Irq face: `store` requires `Atomic[T]`. The fix-it points at the
// atomic cell (the ISR's accesses must be atomic - same rule as the
// thread domain, enforced on the ISR signature).
struct Reg { v: Int }

#[irq(level = 1)]
fn on_tick(c: shared[Reg]) eff(Irq) {
    c.store(1)                      // E-LS-RACE: store requires Atomic[T]
}

fn main() -> Int {
    let r = Reg { v: 0 };
    raise_irq(1, r);
    r.v
}
