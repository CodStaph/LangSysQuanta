/* c-ref/ring-buffer-timeout.c — the ring-buffer maintenance variant (S4-5):
 * the base SPSC ring + a pop-with-timeout face (a deadline check - the
 * maintenance task adds timed waits to the consumer).
 *
 * Build: clang -O2 -o ring-buffer-timeout.exe ring-buffer-timeout.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>

/* SPSC ring with a timeout index (the maintenance face) */
typedef struct {
    uint64_t buf[4];
    atomic_uint_fast64_t head;
    atomic_uint_fast64_t tail;
    uint64_t deadline;  /* the timeout: head must reach it */
} Ring;

static void rb_push(Ring *q, uint64_t v) {
    uint64_t slot = atomic_fetch_add_explicit(&q->tail, 1, memory_order_seq_cst);
    q->buf[slot % 4] = v;
}

/* pop with timeout: -1 when the deadline passes before an element */
static int64_t rb_pop_timed(Ring *q, uint64_t now) {
    if (atomic_load_explicit(&q->head, memory_order_seq_cst) >= q->deadline)
        return -1;
    uint64_t slot = atomic_fetch_add_explicit(&q->head, 1, memory_order_seq_cst);
    return (int64_t)q->buf[slot % 4];
}

int main(void) {
    Ring q;
    atomic_init(&q.head, 0);
    atomic_init(&q.tail, 0);
    for (int i = 0; i < 4; i++) q.buf[i] = 0;
    q.deadline = 2;  /* two elements are due */
    rb_push(&q, 10);
    rb_push(&q, 20);
    int64_t a = rb_pop_timed(&q, 1);
    int64_t b = rb_pop_timed(&q, 2);
    int64_t c = rb_pop_timed(&q, 3);  /* past the deadline */
    if (a != 10 || b != 20 || c != -1) return 2;
    return 0;
}
