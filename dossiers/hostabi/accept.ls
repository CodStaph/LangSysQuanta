// Dossier P-A / accept — host-ABI 试点：模块经函数指针表调用宿主能力。
// Target: 07 §3.1 P-A（R2 host-ABI 表：L-Sys 模块只声明、经表调用，宿主拥有
// 函数体）；SD3（08 §1）——解释器内建宿主表的同构前身。
// Status: checker ACCEPT + F0 解释器经表调用走通（差分 agree 面）。
//
// 试点形态：模块侧只见 extern 声明（abi + 签名），调用点走绑定校验
// （E-LS-ABI 静态面）；宿主侧（解释器内建表）拥有 host_puts/host_add
// 的实现。底座 M1 的版本化 host-ABI 表与本试点同构（07 §3.5 接缝）。

extern "host" fn host_puts(msg: Str);
extern "host" fn host_add(a: Int, b: Int) -> Int;

fn main() -> Int {
    host_puts("P-A pilot: calling host capabilities through the table");
    let base = host_add(20, 22);
    let grown = host_add(base, 8);
    grown
}
