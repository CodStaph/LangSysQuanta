/* c-ref/ring-buffer.c — 环形缓冲试金石的 C 参照实现（GS1 #19）。
 *
 * 对照档案：dossiers/lockfree/accept.ls（SPSC 环：head/tail 原子索引
 * RMW 同步，队体普通数组）。
 * 本参照与 L-Sys 档案及 rust-ref/19-ring-buffer.rs **逻辑等价**。
 *
 * 构建：clang -O2 -o ring-buffer.exe ring-buffer.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>

/* SPSC 环形缓冲（与 L-Sys Queue 一比一：容量 4） */
typedef struct {
    uint64_t buf[4];
    atomic_uint_fast64_t head;
    atomic_uint_fast64_t tail;
} RingBuffer;

static void rb_push(RingBuffer *q, uint64_t v) {
    uint64_t slot = atomic_fetch_add_explicit(&q->tail, 1, memory_order_seq_cst);
    q->buf[slot % 4] = v;
}

static uint64_t rb_pop(RingBuffer *q) {
    uint64_t slot = atomic_fetch_add_explicit(&q->head, 1, memory_order_seq_cst);
    return q->buf[slot % 4];
}

int main(void) {
    RingBuffer q;
    atomic_init(&q.head, 0);
    atomic_init(&q.tail, 0);
    for (int i = 0; i < 4; i++) q.buf[i] = 0;
    /* FIFO 校验（同 L-Sys 试点断言）：push 10/20/30/40，pop 加权和 300 */
    rb_push(&q, 10);
    rb_push(&q, 20);
    rb_push(&q, 30);
    rb_push(&q, 40);
    uint64_t d0 = rb_pop(&q), d1 = rb_pop(&q), d2 = rb_pop(&q), d3 = rb_pop(&q);
    uint64_t weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    uint64_t total = d0 + d1 + d2 + d3;
    if (weighted != 300 || total != 100) return 2;
    /* 等量工作：10 万次入出对（同规模循环） */
    for (int i = 0; i < 100000; i++) {
        rb_push(&q, (uint64_t)i);
        (void)rb_pop(&q);
    }
    return 0;
}
