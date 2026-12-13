/* c-ref/lockfree.c — 无锁队列试金石的 C 参照实现（GS1 D-GS1-3）。
 *
 * 对照档案：dossiers/lockfree/accept.ls（SD4 试金石一——SPSC 无锁环：
 * head/tail 原子索引 fetch_add RMW 同步，队体普通数组）。
 * 本参照与 L-Sys 档案及 rust-ref/lockfree.rs **逻辑等价**。
 *
 * 构建：clang -O2 -o lockfree.exe lockfree.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>

/* SPSC 无锁环（与 L-Sys 档案 Queue 一比一：容量 4） */
typedef struct {
    uint64_t buf[4];
    _Atomic uint64_t head;
    _Atomic uint64_t tail;
} Queue;

static void enqueue(Queue *q, uint64_t v) {
    uint64_t slot = atomic_fetch_add_explicit(&q->tail, 1, memory_order_seq_cst);
    q->buf[slot % 4] = v;
}

static uint64_t dequeue(Queue *q) {
    uint64_t slot = atomic_fetch_add_explicit(&q->head, 1, memory_order_seq_cst);
    return q->buf[slot % 4];
}

int main(void) {
    Queue q;
    atomic_init(&q.head, 0);
    atomic_init(&q.tail, 0);
    for (int i = 0; i < 4; i++) q.buf[i] = 0;
    /* FIFO 校验（同 L-Sys 试点断言） */
    enqueue(&q, 10);
    enqueue(&q, 20);
    enqueue(&q, 30);
    enqueue(&q, 40);
    uint64_t d0 = dequeue(&q), d1 = dequeue(&q), d2 = dequeue(&q), d3 = dequeue(&q);
    uint64_t weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    if (weighted != 300) return 2;
    /* 等量工作：10 万次入出对（同规模循环） */
    for (int i = 0; i < 100000; i++) {
        enqueue(&q, (uint64_t)i);
        (void)dequeue(&q);
    }
    return 0;   /* 与 L-Sys lockfree 档案同退出码（0 = 完成面） */
}
