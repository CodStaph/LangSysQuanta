// S3-5 DMA transfer API positive (H-LS-16 Dma half): dma_map produces
// the linear DmaToken (Result-typed - the error face); the token moves
// through the transfer (move into consume - consumed exactly once;
// dropping it is E-LS-LEAK, the reject twin). The buffer ownership
// transfers back as iso (provenance transfer - the general iso rules).
#[nondet]
fn main() -> Result[Int, Error] eff(Dma) {
    let buf = [1, 2, 3, 4];
    let t = dma_map(buf)?;
    consume(t)
}

#[nondet]
fn consume(t: DmaToken) -> Int eff(Dma) {
    0
}
