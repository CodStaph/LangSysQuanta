/* c-ref/scheduler.c — 调度器试金石的 C 参照实现（GS1 #21）。
 *
 * 对照档案：dossiers/scheduler/accept.ls（SD9，单线程协作式
 * round-robin：任务表剩余量子＋就绪环＋主循环派发）。
 * 本参照与 L-Sys 档案及 rust-ref/21-scheduler.rs **逻辑等价**。
 *
 * 构建：clang -O2 -o scheduler.exe scheduler.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>

/* 调度器（与 L-Sys Scheduler 一比一：任务剩余量子＋就绪环）；
 * ready 容量 12（LS-CORPUS 小批修复：原 ready[8] 线性队列 tail 达 9
 * ——ready[8] 越界写落在相邻字段，UB 借布局存活仍 rc 9。3 seed ＋
 * 6 回队＝最多 9 次写（索引用 0..8），12 带边界余量且与 L-Sys
 * 镜像同容；tick 数与 rc 契约不变） */
typedef struct {
    uint64_t ready[12];
    size_t   head, tail;
    uint64_t t1, t2, t3;
    _Atomic uint64_t done;
} Scheduler;

static void scheduler_new(Scheduler *s) {
    s->head = s->tail = 0;
    s->t1 = s->t2 = s->t3 = 3;
    atomic_init(&s->done, 0);
}

/* seed 就绪队列（对应 L-Sys `s.ready[0]=0; s.ready[1]=1; s.ready[2]=2;`） */
static void scheduler_seed(Scheduler *s) {
    s->ready[0] = 0; s->ready[1] = 1; s->ready[2] = 2;
    s->tail = 3;
}

/* 跑一个量子（对应 L-Sys quantum(s, id)：递减剩余、累加 done、未完回队） */
static void quantum(Scheduler *s, uint64_t id) {
    switch (id) {
    case 0:
        s->t1 -= 1;
        atomic_fetch_add_explicit(&s->done, 1, memory_order_seq_cst);
        if (s->t1 > 0) { s->ready[s->tail++] = 0; }
        break;
    case 1:
        s->t2 -= 1;
        atomic_fetch_add_explicit(&s->done, 1, memory_order_seq_cst);
        if (s->t2 > 0) { s->ready[s->tail++] = 1; }
        break;
    default:
        s->t3 -= 1;
        atomic_fetch_add_explicit(&s->done, 1, memory_order_seq_cst);
        if (s->t3 > 0) { s->ready[s->tail++] = 2; }
        break;
    }
}

int main(void) {
    Scheduler s;
    scheduler_new(&s);
    scheduler_seed(&s);
    /* 主循环（与 L-Sys 试点 while done < 9 一比一） */
    while (atomic_load_explicit(&s.done, memory_order_seq_cst) < 9) {
        if (s.head == s.tail) return 2;   /* 就绪环空 = 死锁面（不应达） */
        uint64_t id = s.ready[s.head++];
        quantum(&s, id);
    }
    if (atomic_load_explicit(&s.done, memory_order_seq_cst) != 9) return 3;
    /* 等量工作：100 组同结构调度（每组 9 量子） */
    for (int g = 0; g < 100; g++) {
        Scheduler s2;
        scheduler_new(&s2);
        scheduler_seed(&s2);
        while (atomic_load_explicit(&s2.done, memory_order_seq_cst) < 9) {
            if (s2.head == s2.tail) return 4;
            quantum(&s2, s2.ready[s2.head++]);
        }
    }
    return 9;   /* 与 L-Sys scheduler 档案同退出码（9 = 完成面） */
}
