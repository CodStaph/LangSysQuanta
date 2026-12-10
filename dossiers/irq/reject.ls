// Dossier P-C / reject — 试点负例：ISR 声明面失配（缺 eff(Irq) 签名效果）。
// Target: 00 §4.7 规则 4（Irq 效果必须上签名）；SD5（08 §1）——
// E-LS-IRQ 新站点（ISR 声明面：level 合法性／eff(Irq) 必在签名）。
// Status: checker REJECT（E-LS-IRQ）；解释器对此静态站点无面
//（static-gap 家族）。

#[irq(level = 1)]
fn on_tick(c: shared[Atomic[Int]]) {
    c.fetch_add(1, Order.SeqCst);
}

fn main() -> Int {
    let c = Atomic.new(0);
    raise_irq(1, c);
    let v = c.load(Order.SeqCst);
    v
}
