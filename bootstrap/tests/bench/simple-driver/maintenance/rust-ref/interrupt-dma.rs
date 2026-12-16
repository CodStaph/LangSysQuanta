//! rust-ref/interrupt-dma.rs — the simple-driver maintenance variant
//! (S4-5): the base ISR-driven driver + a DMA transfer face (the ISR
//! primes a DMA descriptor; the transfer completes asynchronously).

struct Uart {
    buf: [u8; 16],
    dma_active: bool,
    dma_done: bool,
    len: u32,
}

impl Uart {
    fn new() -> Self {
        Uart {
            buf: [0; 16],
            dma_active: false,
            dma_done: false,
            len: 0,
        }
    }

    /// the ISR (the base face): receive a byte into the buffer
    fn isr_recv(&mut self, b: u8) {
        // a static pos (the ISR's cursor across calls)
        if Uart::static_pos() < 16 {
            self.buf[Uart::static_pos()] = b;
            Uart::set_static_pos(Uart::static_pos() + 1);
        }
    }

    /// the maintenance face: prime a DMA transfer
    fn dma_prime(&mut self, len: u32) {
        self.len = len;
        self.dma_active = true;
        self.dma_done = false;
    }

    /// the DMA completion (asynchronous - the maintenance semantics)
    fn dma_complete(&mut self) {
        self.dma_active = false;
        self.dma_done = true;
    }
}

// the ISR's static cursor
static mut POS: usize = 0;

impl Uart {
    fn static_pos() -> usize {
        unsafe { POS }
    }
    fn set_static_pos(p: usize) {
        unsafe { POS = p };
    }
}

fn main() {
    let mut u = Uart::new();
    // the base: an ISR-driven receive
    u.isr_recv(b'H');
    u.isr_recv(b'i');
    if u.buf[0] != b'H' || u.buf[1] != b'i' {
        std::process::exit(2);
    }
    // the maintenance: a DMA transfer of 4 bytes, completing async
    u.dma_prime(4);
    if !u.dma_active || u.dma_done {
        std::process::exit(3);
    }
    u.dma_complete();
    if u.dma_active || !u.dma_done {
        std::process::exit(4);
    }
    if u.len != 4 {
        std::process::exit(5);
    }
}
