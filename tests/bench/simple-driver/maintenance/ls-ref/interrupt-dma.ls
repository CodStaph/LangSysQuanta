// ls-ref/interrupt-dma.ls — the simple-driver maintenance variant
// (R6: the equal-work rewrite): the ISR-driven receive + a DMA
// transfer face. Same state machine as c-ref/interrupt-dma.c:
// isr_recv writes bytes at a persistent position (the C's
// function-static pos rides a state cell here — SAFE-SUBSET has no
// function-static), dma_prime sets len/active, dma_complete flips
// the flags — the same field writes and the same assertion faces.
// Exit codes match the C contract: 2=recv, 3=prime state, 4=complete
// state, 5=len, 0=ok.
// u[0]=dma_active, u[1]=dma_done, u[2]=len (the C's volatile ints);
// pos[0]=the receive position.
fn isr_recv(buf: Array[Int, 16], pos: Array[Int, 1], b: Int) -> Int {
    if pos[0] < 16 {
        buf[pos[0]] = b;
        pos[0] = pos[0] + 1;
    }
    return 0;
}

fn dma_prime(u: Array[Int, 3], len: Int) -> Int {
    u[2] = len;
    u[0] = 1;
    u[1] = 0;
    return 0;
}

fn dma_complete(u: Array[Int, 3]) -> Int {
    u[0] = 0;
    u[1] = 1;
    return 0;
}

fn main() -> Int {
    let buf: Array[Int, 16] = Array.zeroed(16);
    let pos: Array[Int, 1] = Array.zeroed(1);
    let u: Array[Int, 3] = Array.zeroed(3);   // dma_active=0, dma_done=0, len=0
    // the base: an ISR-driven receive ('H' = 72, 'i' = 105 — the
    // c-ref's char literals as the U8/Int carry)
    isr_recv(buf, pos, 72);
    isr_recv(buf, pos, 105);
    if buf[0] != 72 || buf[1] != 105 { return 2; }
    // the maintenance: a DMA transfer of 4 bytes, completing async
    dma_prime(u, 4);
    if u[0] != 1 || u[1] != 0 { return 3; }
    dma_complete(u);
    if u[0] != 0 || u[1] != 1 { return 4; }
    if u[2] != 4 { return 5; }
    return 0;
}
