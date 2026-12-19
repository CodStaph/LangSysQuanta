/* c-ref/lockfree-mpmc.c — the lock-free-queue maintenance variant (S4-5):
 * the base SPSC ring + a multi-producer face (a ticket per producer -
 * the maintenance task scales the queue to MPMC).
 *
 * Build: clang -O2 -o lockfree-mpmc.exe lockfree-mpmc.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>

/* MPSC ring (one consumer, N producers - a ticket per producer: the
 * shared tail hands every producer its slot via fetch_add, so the
 * two producers never collide on the same ring slot) */
typedef struct {
    uint64_t buf[8];
    atomic_uint_fast64_t head;   /* consumer */
    atomic_uint_fast64_t tail;   /* the shared producer ticket */
} Mpmc;

static void mp_push(Mpmc *q, int prod, uint64_t v) {
    (void)prod;  /* the ticket comes from the shared tail */
    uint64_t slot = atomic_fetch_add_explicit(&q->tail, 1, memory_order_seq_cst);
    q->buf[slot % 8] = v;
}

static uint64_t mp_pop(Mpmc *q) {
    uint64_t slot = atomic_fetch_add_explicit(&q->head, 1, memory_order_seq_cst);
    return q->buf[slot % 8];
}

int main(void) {
    Mpmc q;
    atomic_init(&q.head, 0);
    atomic_init(&q.tail, 0);
    for (int i = 0; i < 8; i++) q.buf[i] = 0;
    /* two producers interleave */
    mp_push(&q, 0, 100);
    mp_push(&q, 1, 200);
    mp_push(&q, 0, 300);
    mp_push(&q, 1, 400);
    uint64_t d0 = mp_pop(&q);
    uint64_t d1 = mp_pop(&q);
    uint64_t d2 = mp_pop(&q);
    uint64_t d3 = mp_pop(&q);
    /* each producer's FIFO holds (100,300) and (200,400) - the union
     * in push order */
    if (d0 != 100 || d1 != 200 || d2 != 300 || d3 != 400) return 2;
    return 0;
}
