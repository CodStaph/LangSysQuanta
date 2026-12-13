// S3-3 Irq-domain positive (H-LS-16): the ISR (irq domain) mutates a
// shared ATOMIC cell through the raise_irq dispatch - the kernel.ls
// shape in the conformance face. Cross-domain pairs are both atomic
// (the ISR's fetch_add and the thread's load), so no Irq race: the
// ISR's accesses must be atomic (R6's Irq face); the raise_irq
// builtin dispatches to the registered ISR synchronously (the
// single-domain injection model).
#[irq(level = 1)]
fn on_tick(c: shared[Atomic[Int]]) eff(Irq) {
    c.fetch_add(1, Order.SeqCst)
}

fn main() -> Int {
    let c = Atomic.new(0);
    raise_irq(1, c);
    raise_irq(1, c);
    c.load(Order.SeqCst)   // two injected ticks: 2
}
