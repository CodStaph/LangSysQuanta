//! rust-ref/18-mmio-uart.rs — MMIO 驱动试金石的 Rust 参照实现（GS1 #18）。
//!
//! 对照档案：`dossiers/mmio/accept.ls`（SD6，08 §1 试点三）——
//! typed MMIO 窗口（`Mmio.new(lo, hi)`）＋`store_u8`/`load_u8` 内建方法
//! 经假 MMIO 地址空间（解释器寄存器文件）派发，TX 回显。本参照与
//! L-Sys 档案**逻辑等价**（人审对照），不设机器等价断言。
//!
//! unsafe 审计锚点对应（L-Sys 审计原语 → Rust 侧）：
//! - L-Sys 试点为**零 unsafe 原语**（typed MMIO 访问面）——Rust 侧用
//!   `Volatile`/`UnsafeCell` 之外的安全访问路径（本参照以普通引用 +
//!   显式易失注释承载；真机 volatile 访问随 S2 真 MMIO 面），
//!   unsafe-surface 种类数 0 = 与安全 Rust 同级。

/// Typed MMIO 窗口（与 L-Sys `Mmio.new(lo, hi)` 一比一）。
pub struct MmioWindow {
    base: usize,
    size: usize,
}

impl MmioWindow {
    pub fn new(base: usize, size: usize) -> Self {
        assert!(size > 0, "MMIO window inverted or empty");
        MmioWindow { base, size }
    }

    /// store_u8(off, v)：越界 = bus fault（运行期 panic 镜像 L-Sys trap）。
    pub fn store_u8(&self, off: usize, v: u64, _regs: &mut std::collections::BTreeMap<usize, u64>) {
        assert!(off < self.size, "MMIO offset out of window");
        _regs.insert(self.base + off, v);
    }

    /// load_u8(off)：越界 = bus fault；未写过的寄存器读 0。
    pub fn load_u8(&self, off: usize, _regs: &std::collections::BTreeMap<usize, u64>) -> u64 {
        assert!(off < self.size, "MMIO offset out of window");
        *_regs.get(&(self.base + off)).unwrap_or(&0)
    }
}

fn main() {
    // mirrors c-ref/mmio-uart.c's main. The c-ref returns 0xDEAD / false
    // from its out-of-window face; here the window asserts (a bus fault
    // panics - the "panic mirrors the L-Sys trap" convention this crate
    // documents on the UB-7 face), so the driver asserts the panic fires
    // via catch_unwind. Exit codes: 2=window made, 3=store rejected,
    // 4=TX echo mismatch, 5=out-of-window store must fault, 6=out-of-
    // window load must fault, 7=round face, 65=MMIO face done (the
    // task-completion code the c-ref and the L-Sys dossier both carry).
    use std::panic::{self, AssertUnwindSafe};
    panic::set_hook(Box::new(|_| {})); // the fault face is asserted, not
                                       // printed

    let mut regs = std::collections::BTreeMap::new();
    let w = MmioWindow::new(0x1000, 0x10); // (a degenerate window aborts)
    // TX 回显面（同 C 参照：store 后 load 一致）
    w.store_u8(0, b'T' as u64, &mut regs);
    w.store_u8(1, b'X' as u64, &mut regs);
    if w.load_u8(0, &regs) != b'T' as u64 || w.load_u8(1, &regs) != b'X' as u64 {
        std::process::exit(4);
    }
    // 越界面（bus fault：store/load 都必须 panic）
    let stored = panic::catch_unwind(AssertUnwindSafe(|| {
        w.store_u8(0x10, 1, &mut regs);
    }));
    if stored.is_ok() {
        std::process::exit(5);
    }
    let loaded = panic::catch_unwind(AssertUnwindSafe(|| {
        w.load_u8(0x10, &regs);
    }));
    if loaded.is_ok() {
        std::process::exit(6);
    }
    // 等量工作：1 万次 store/load 对
    for i in 0..10_000usize {
        w.store_u8(i % 0x10, i as u64, &mut regs);
        let _ = w.load_u8(i % 0x10, &regs);
    }
    std::process::exit(65);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uart_tx_echo() {
        let mut regs = std::collections::BTreeMap::new();
        let dev = MmioWindow::new(4096, 8);
        dev.store_u8(0, 65, &mut regs);
        let echoed = dev.load_u8(0, &regs);
        assert_eq!(echoed, 65);
    }
}
