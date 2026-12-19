//! rust-ref/20-interrupt.rs — 中断处理试金石的 Rust 参照实现（GS1 #20）。
//!
//! 对照档案：`dossiers/irq/accept.ls`（SD5，可注入 IRQ 模型——
//! ISR 经共享原子单元格与主循环交换状态，注入点前后主循环可观察突变）。
//! 本参照与 L-Sys 档案**逻辑等价**（人审对照），不设机器等价断言。
//!
//! unsafe 审计锚点对应（L-Sys 审计原语 → Rust 侧）：
//! - L-Sys 试点为**零 unsafe 原语**（ISR 声明＋注入派发＋共享交换三面
//!   安全子集内）——Rust 侧同样全程安全（`AtomicU64`＋普通帧调用），
//!   unsafe-surface 种类数 0 = 与安全 Rust 同级（sd5 试点结论同款）；
//! - UB-7 面：除零＝定义行为 abort——参照侧以 panic 镜像（运行期
//!   oracle 可断言退出码，非未定义结果）。

/// ISR 共享状态（与 L-Sys 试点 `#[irq(level = 1)] fn on_tick(c: shared[Atomic[Int]])` 一比一）。
pub struct SharedCounter {
    cell: std::sync::atomic::AtomicU64,
}

impl SharedCounter {
    pub fn new(v: u64) -> Self {
        SharedCounter { cell: std::sync::atomic::AtomicU64::new(v) }
    }

    /// ISR 体：`fetch_add` 原子增量（对应 L-Sys `c.fetch_add(1, Order.SeqCst)`）。
    pub fn isr_tick(&self) {
        self.cell.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
    }

    /// 主循环观察（对应 L-Sys `c.load(Order.SeqCst)`）。
    pub fn observe(&self) -> u64 {
        self.cell.load(std::sync::atomic::Ordering::SeqCst)
    }
}

/// raise_irq(level, arg) 的同步孪生：派发注册 ISR 当帧调用
/// （单线程模型下「异步」＝在注入点同步发生；对应 L-Sys raise_irq 内建）。
pub fn raise_irq(counter: &SharedCounter) {
    counter.isr_tick();
}

fn main() {
    // mirrors c-ref/interrupt.c's main: three injections observed from the
    // main loop (0 -> 3), then 100_000 injection/observe rounds. Exit
    // codes: 2=observe!=3, 3=injection done (the task-completion code the
    // c-ref and the L-Sys dossier both carry).
    let c = SharedCounter::new(0);
    raise_irq(&c);
    raise_irq(&c);
    raise_irq(&c);
    if c.observe() != 3 {
        std::process::exit(2);
    }
    for _ in 0..100_000 {
        raise_irq(&c);
        let _ = c.observe();
    }
    std::process::exit(3);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn injection_observability() {
        let c = SharedCounter::new(0);
        // 第一次注入：ISR 跑一次，c: 0 -> 1
        raise_irq(&c);
        let v1 = c.observe();
        // 第二次注入：c: 1 -> 2（注入点之间主循环可观察状态）
        raise_irq(&c);
        let v2 = c.observe();
        // 两次注入各自的增量都被观察到（v1=1, v2=2）
        assert_eq!((v1, v2), (1, 2));
    }

    #[test]
    fn ub7_div_zero_abort() {
        // UB-7 面：除零＝定义行为 abort（运行期 panic 镜像 L-Sys trap；
        // oracle = 退出码，非未定义结果）。
        let result = std::panic::catch_unwind(|| {
            let z: u64 = 0;
            let _ = 1u64 / z;
        });
        assert!(result.is_err());
    }
}
