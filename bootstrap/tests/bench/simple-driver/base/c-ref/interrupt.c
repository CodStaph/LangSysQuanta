/* c-ref/interrupt.c — 中断处理试金石的 C 参照实现（GS1 #20）。
 *
 * 对照档案：dossiers/irq/accept.ls（SD5，可注入 IRQ 模型——ISR 经
 * 共享原子单元格与主循环交换状态）。
 * 本参照与 L-Sys 档案及 rust-ref/20-interrupt.rs **逻辑等价**。
 *
 * 构建：clang -O2 -o interrupt.exe interrupt.c
 */
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>

/* ISR 共享状态（与 L-Sys `#[irq] fn on_tick(c: shared[Atomic[Int]])` 一比一） */
typedef struct {
    _Atomic uint64_t cell;
} SharedCounter;

static void isr_tick(SharedCounter *c) {
    atomic_fetch_add_explicit(&c->cell, 1, memory_order_seq_cst);
}

static uint64_t observe(const SharedCounter *c) {
    return atomic_load_explicit(&c->cell, memory_order_seq_cst);
}

/* raise_irq(level, arg) 的同步孪生：派发注册 ISR 当帧调用 */
static void raise_irq(int level, SharedCounter *arg) {
    (void)level;
    isr_tick(arg);
}

int main(void) {
    SharedCounter c;
    atomic_init(&c.cell, 0);
    /* 注入 3 次：主循环可观察 0→3 的突变（同 L-Sys 试点断言） */
    raise_irq(1, &c);
    raise_irq(1, &c);
    raise_irq(1, &c);
    if (observe(&c) != 3) return 2;
    /* 等量工作：10 万次注入观察循环 */
    for (int i = 0; i < 100000; i++) {
        raise_irq(1, &c);
        (void)observe(&c);
    }
    return 3;   /* 与 L-Sys irq 档案同退出码（3 = 注入后观察面） */
}
