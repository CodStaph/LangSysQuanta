// ls-ref/interrupt.ls — interrupt handler (R6: the equal-work
// rewrite). Equal work to c-ref/interrupt.c: the ISR/shared-cell
// face — every injected tick is one atomic fetch_add on the shared
// cell, every observation one atomic load. The c-ref's trivial
// raise_irq passthrough ((void)level + a tail call to isr_tick) is
// inlined here — zero work either way (the language's raise_irq
// vocabulary belongs to the interpreter's registered-ISR model, not
// the single-file bench face).
// Exit codes match the C contract: 2=observe!=3, 3=injection face
// complete (the task-code face).
fn isr_tick(c: shared[Atomic[Int]]) -> Int {
    c.fetch_add(1, Order.SeqCst);
    return 0;
}

fn observe(c: shared[Atomic[Int]]) -> Int {
    return c.load(Order.SeqCst);
}

fn main() -> Int {
    let c = Atomic.new(0);
    // three injections: the main loop observes 0 -> 3 (the dossier's
    // same assertion face)
    isr_tick(c);
    isr_tick(c);
    isr_tick(c);
    if observe(c) != 3 { return 2; }
    // equal work: 100000 injection/observe cycles (the c-ref's scale)
    let i: Int = 0;
    while i < 100000 {
        isr_tick(c);
        observe(c);
        i = i + 1;
    }
    return 3;
}
