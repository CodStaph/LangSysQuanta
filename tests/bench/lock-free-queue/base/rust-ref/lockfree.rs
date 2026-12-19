//! rust-ref/lockfree.rs — 无锁队列试金石的 Rust 参照实现（GS1 D-GS1-3）。
//!
//! 对照档案：`dossiers/lockfree/accept.ls`（SD4，08 §1 试点一）——
//! SPSC 无锁环：head/tail 原子索引（fetch_add RMW 同步），队体普通数组。
//! 本参照与 L-Sys 档案**逻辑等价**（人审对照），不设机器等价断言。
//!
//! unsafe 审计锚点对应（L-Sys 审计原语 → Rust 侧）：
//! - L-Sys 试点为**零 unsafe 原语**（安全子集目标形态）——Rust 侧
//!   同样全程安全原子（`AtomicU64::fetch_add`），无对应审计锚点。
//!   这正是试金石结论：无锁队列在 L-Sys 安全子集内可表达（S0″ 验证
//!   面），unsafe-surface 种类数 0 = 与安全 Rust 同级。

/// SPSC 无锁环（与 L-Sys 档案 Queue 一比一）。
/// buf 经 RefCell 承载内部可变（L-Sys 解释器共享可变模型 Rc<RefCell>
/// 的安全 Rust 对照；索引单元格 head/tail 为真原子）。
pub struct Queue {
    buf: std::cell::RefCell<[u64; 4]>,
    head: std::sync::atomic::AtomicU64,
    tail: std::sync::atomic::AtomicU64,
}

impl Queue {
    pub fn new() -> Self {
        Queue {
            buf: std::cell::RefCell::new([0; 4]),
            head: std::sync::atomic::AtomicU64::new(0),
            tail: std::sync::atomic::AtomicU64::new(0),
        }
    }

    /// 入队：tail.fetch_add 原子保留槽位（返回旧值＝槽位号），写数据。
    /// 对应 L-Sys：`let slot = q.tail.fetch_add(1, Order.SeqCst); q.buf[slot] = v;`
    pub fn enqueue(&self, v: u64) {
        let slot = self.tail.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        self.buf.borrow_mut()[(slot % 4) as usize] = v;
    }

    /// 出队：head.fetch_add 原子消费槽位，读数据。
    /// 对应 L-Sys：`let slot = q.head.fetch_add(1, Order.SeqCst); q.buf[slot]`
    pub fn dequeue(&self) -> u64 {
        let slot = self.head.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        self.buf.borrow()[(slot % 4) as usize]
    }
}

fn main() {
    // mirrors c-ref/lockfree.c's main: the FIFO assertion (weighted sum
    // 300), then 100_000 paired enqueue/dequeue rounds on the same
    // (wrapping) ring. Exit codes: 2=wrong order, 0=ok.
    let q = Queue::new();
    q.enqueue(10);
    q.enqueue(20);
    q.enqueue(30);
    q.enqueue(40);
    let d0 = q.dequeue();
    let d1 = q.dequeue();
    let d2 = q.dequeue();
    let d3 = q.dequeue();
    let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    if weighted != 300 {
        std::process::exit(2);
    }
    for i in 0..100_000u64 {
        q.enqueue(i);
        let _ = q.dequeue();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fifo_order_and_values() {
        let q = Queue::new();
        q.enqueue(10);
        q.enqueue(20);
        q.enqueue(30);
        q.enqueue(40);
        // FIFO 校验：加权和 10*1+20*2+30*3+40*4 = 300；元素和 100。
        let d0 = q.dequeue();
        let d1 = q.dequeue();
        let d2 = q.dequeue();
        let d3 = q.dequeue();
        let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
        let total = d0 + d1 + d2 + d3;
        assert_eq!((weighted, total), (300, 100));
    }
}
