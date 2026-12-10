// Dossier P-C / accept — 中断处理试点（可注入 IRQ 模型＋ISR 语义面）。
// Target: spec/ub.md §3 UB-7 面（运行期 oracle：trap＝定义行为 abort）／
// 00 §9 冻结面（#[irq(level = N)]＋eff(Irq) 签名规则）；SD5（08 §1 试点二）。
// Status: checker ACCEPT（ISR 声明面：level 合法＋eff(Irq) 在签名）＋
// 解释器 IRQ 注入差分 agree（raise_irq 派发 ISR，共享单元格突变对
// 注入点可见——中断语义的单线程镜像）。
//
// 试点形态：ISR 经 #[irq(level = N)] 声明（检查器面：level 封闭 0..=7、
// Irq 效果必须上签名——00 §4.7 规则 4）；raise_irq(level, arg) 内建
// 注入点把该 level 的 ISR 当帧调用（硬件 raise 点的同步孪生；单线程
// 模型下「异步」＝在注入点同步发生）。ISR 经共享原子单元格与主循环
// 交换状态——注入前后主循环观察到突变（中断域共享可见性）。

#[irq(level = 1)]
fn on_tick(c: shared[Atomic[Int]]) eff(Irq) {
    c.fetch_add(1, Order.SeqCst);
}

fn main() -> Int {
    let c = Atomic.new(0);
    // 第一次注入：ISR 跑一次，c: 0 -> 1
    raise_irq(1, c);
    let v1 = c.load(Order.SeqCst);
    // 第二次注入：c: 1 -> 2（注入点之间主循环可观察状态）
    raise_irq(1, c);
    let v2 = c.load(Order.SeqCst);
    // 返回 3 = 两次注入各自的增量都被观察到（1 + 2 的增量和）
    v1 + v2
}
