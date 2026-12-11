// S1-5 T2 并发面试金石（09 §2）：spawn/join ＋共享可见性。
// 试点形态：两个 spawned 任务各自对一个 shared[Atomic[Int]] 单元格做
// fetch_add RMW（共享可见性的运行时镜像——两任务经同一单元格别名
// 互见）；join 收集两结果。run-to-completion 参考模型下确定性：
// 任务在 spawn 点同步跑完，单元格跨任务边界可见。
//
// 试金石结论：T2 spawn 并发面在 L-Sys 安全子集内可表达——零 unsafe
// 原语；解释器 spawn/join＋共享可见性为系统级语义的可执行证据。

fn bump(cell: shared[Atomic[Int]], by: Int) -> Int {
    cell.fetch_add(by, Order.SeqCst)
}

fn spawn_tasks(cell: shared[Atomic[Int]]) eff(Spawn) {
    let h1 = spawn bump(cell, 10);   // 任务一：cell += 10（返回旧值 0）
    let h2 = spawn bump(cell, 20);   // 任务二：cell += 20（返回旧值 10）
    let r1 = join(h1);
    let r2 = join(h2);
    let _ = (r1, r2);
}

fn main() -> Int eff(Spawn) {
    let cell = Atomic.new(0);
    spawn_tasks(cell);
    // run-to-completion：两任务各返回 RMW 前的旧值（0 与 10）；
    // 共享单元格终值 30（跨任务可见性由共享模型承载）。
    cell.load(Order.SeqCst) - 30
}
