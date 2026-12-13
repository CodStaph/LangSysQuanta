// EXPECT: E-LS-RACE
// S3-5 DMA domain negative (H-LS-16): the DMA engine's buffer is a
// shared NON-ATOMIC cell - a cross-domain conflict (the DMA engine's
// plain write vs. the thread's plain read) that R6 rejects at the Dma
// face: `store` requires `Atomic[T]`. The DMA buffer accesses must be
// atomic (same rule as the Irq face - the transfer API's buffer must
// be an atomic cell or accessed via iso).
#[nondet]
fn dma_write(c: shared[Cell[Int]]) eff(Dma) {
    c.store(1)                      // E-LS-RACE: store requires Atomic[T]
}
