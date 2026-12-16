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
