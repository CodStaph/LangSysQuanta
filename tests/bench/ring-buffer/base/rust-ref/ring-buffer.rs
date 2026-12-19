//! rust-ref/19-ring-buffer.rs — 环形缓冲试金石的 Rust 参照实现（GS1 #19）。
//!
//! 对照档案：`dossiers/lockfree/accept.ls`（SD4，SPSC 环的同族经典——
//! 环形缓冲：head/tail 原子索引 RMW 同步，队体普通数组）。
//! 本参照与 L-Sys 档案**逻辑等价**（人审对照），不设机器等价断言。
//!
//! unsafe 审计锚点对应（L-Sys 审计原语 → Rust 侧）：
//! - L-Sys 试点为**零 unsafe 原语**（安全子集目标形态）——Rust 侧
//!   同样全程安全原子（`AtomicU64::fetch_add`），无对应审计锚点。
//!   unsafe-surface 种类数 0 = 与安全 Rust 同级（sd4 试点结论同款）。

/// SPSC 环形缓冲（与 L-Sys 档案 Queue 一比一：head/tail 原子索引，
/// 队体普通数组；容量 4 与试点面一致）。
pub struct RingBuffer {
    buf: std::cell::RefCell<[u64; 4]>,
    head: std::sync::atomic::AtomicU64,
    tail: std::sync::atomic::AtomicU64,
}

impl RingBuffer {
    pub fn new() -> Self {
        RingBuffer {
            buf: std::cell::RefCell::new([0; 4]),
            head: std::sync::atomic::AtomicU64::new(0),
            tail: std::sync::atomic::AtomicU64::new(0),
        }
    }

    /// 入队：tail.fetch_add 原子保留槽位（返回旧值＝槽位号），写数据。
    /// 对应 L-Sys：`let slot = q.tail.fetch_add(1, Order.SeqCst); q.buf[slot] = v;`
    pub fn push(&self, v: u64) {
        let slot = self.tail.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        self.buf.borrow_mut()[slot as usize % 4] = v;
    }

    /// 出队：head.fetch_add 原子消费槽位，读数据。
    /// 对应 L-Sys：`let slot = q.head.fetch_add(1, Order.SeqCst); q.buf[slot]`
    pub fn pop(&self) -> u64 {
        let slot = self.head.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        self.buf.borrow()[slot as usize % 4]
    }
}

fn main() {
    // mirrors c-ref/ring-buffer.c's main: the FIFO assertion (weighted 300
    // + total 100), then 100_000 paired push/pop rounds on the wrapping
    // ring. Exit codes: 2=wrong order, 0=ok.
    let rb = RingBuffer::new();
    rb.push(10);
    rb.push(20);
    rb.push(30);
    rb.push(40);
    let d0 = rb.pop();
    let d1 = rb.pop();
    let d2 = rb.pop();
    let d3 = rb.pop();
    let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    let total = d0 + d1 + d2 + d3;
    if weighted != 300 || total != 100 {
        std::process::exit(2);
    }
    for i in 0..100_000u64 {
        rb.push(i);
        let _ = rb.pop();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fifo_order_and_values() {
        let rb = RingBuffer::new();
        rb.push(10);
        rb.push(20);
        rb.push(30);
        rb.push(40);
        // FIFO 校验：加权和 10*1+20*2+30*3+40*4 = 300；元素和 100。
        let d0 = rb.pop();
        let d1 = rb.pop();
        let d2 = rb.pop();
        let d3 = rb.pop();
        let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
        let total = d0 + d1 + d2 + d3;
        assert_eq!((weighted, total), (300, 100));
    }
}
