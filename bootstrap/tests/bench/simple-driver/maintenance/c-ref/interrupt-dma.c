/* c-ref/interrupt-dma.c — the simple-driver maintenance variant (S4-5):
 * the base ISR-driven driver + a DMA transfer face (the ISR primes a
 * DMA descriptor; the transfer completes asynchronously).
 *
 * Build: clang -O2 -o interrupt-dma.exe interrupt-dma.c
 */
#include <stdint.h>
#include <stdio.h>

#define BUF 16

typedef struct {
    uint8_t buf[BUF];
    volatile int dma_active;
    volatile int dma_done;
    uint32_t len;
} Uart;

/* the ISR (the base face): receive a byte into the buffer */
static void isr_recv(Uart *u, uint8_t b) {
    static int pos = 0;
    if (pos < BUF) u->buf[pos++] = b;
}

/* the maintenance face: prime a DMA transfer (the ISR's job becomes
 * descriptor setup; the transfer completes asynchronously) */
static void dma_prime(Uart *u, uint32_t len) {
    u->len = len;
    u->dma_active = 1;
    u->dma_done = 0;
}

/* the DMA completion (asynchronous - the maintenance semantics) */
static void dma_complete(Uart *u) {
    u->dma_active = 0;
    u->dma_done = 1;
}

int main(void) {
    Uart u;
    for (int i = 0; i < BUF; i++) u.buf[i] = 0;
    u.dma_active = 0;
    u.dma_done = 0;
    u.len = 0;
    /* the base: an ISR-driven receive */
    isr_recv(&u, 'H');
    isr_recv(&u, 'i');
    if (u.buf[0] != 'H' || u.buf[1] != 'i') return 2;
    /* the maintenance: a DMA transfer of 4 bytes, completing async */
    dma_prime(&u, 4);
    if (!u.dma_active || u.dma_done) return 3;
    dma_complete(&u);
    if (u.dma_active || !u.dma_done) return 4;
    if (u.len != 4) return 5;
    return 0;
}
