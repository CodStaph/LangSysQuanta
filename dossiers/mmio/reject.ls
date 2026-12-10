// Dossier P-D / reject — 试点负例：MMIO 方法在 typed 窗外（接收者非
// Mmio[T]）——UB-11 面：MMIO 访问必须 typed（类型固定＝易失安全面）。
// Target: spec/ub.md §3 UB-11；SD6（08 §1）——E-LS-TYPE 类型面站点。
// Status: checker REJECT（E-LS-TYPE）；解释器对此静态站点无面
//（static-gap 家族）。

fn main() -> Int eff(Hw) {
    let plain = 5;
    plain.store_u8(0, 65)
}
