// Dossier P-D / accept — MMIO 驱动试点（假 MMIO 地址空间＋typed MMIO 面）。
// Target: 00 §9 冻结面（Mmio[T] 类型＋load/store 内建）；spec/ub.md §3 UB-11（MMIO
// 别名：typed Mmio[T] 访问不可别名 UB——类型固定的易失面）；SD6（08 §1 试点三）。
// Status: checker ACCEPT＋解释器假 MMIO 地址空间差分 agree（TX 回显 65）。
//
// 试点形态：`Mmio.new(lo, hi)` 构造 typed MMIO 窗口值（窗口随值走——类型
// Mmio[Int]，base/size 在运行期值上）；`store_u8(off, v)`/`load_u8(off)`
// 内建方法经窗口检查后派发到解释器假 MMIO 寄存器文件（地址→值；越界
// trap＝诚实出口——硬件上越界访问是 bus fault，运行期模型 trap）；
// 访问面声明 eff(Hw)（UB-11：MMIO 访问必须 typed Mmio[T]，类型固定＝
// 易失安全；别名 UB 由类型面封死）。

fn uart_tx(r: Mmio[Int]) -> Int eff(Hw) {
    r.store_u8(0, 65);   // 写 TX 寄存器（偏移 0）
    r.load_u8(0)         // 读回（回显）
}

fn main() -> Int eff(Hw) {
    let dev = Mmio.new(4096, 4104);
    uart_tx(dev)
}
