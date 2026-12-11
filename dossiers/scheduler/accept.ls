// Dossier P-E / accept — 调度器试点（单线程协作式 round-robin 调度）。
// Target: 00 §10.1 对照实现清单（调度器——S0″ 后续面试金石）；SD9（08 §1 后续面）。
// Status: checker ACCEPT＋解释器差分 agree（9 个量子全跑完，done==9）。
//
// 试点形态：任务表（每任务剩余量子数）＋就绪环（任务 id 队列——
// Array[Int, 9]＋head/tail 普通 Int 索引，单线程无需原子）＋主循环
// （while done < 总量子：出队 id → 按 id 派发一个量子 → 未完则回队）。
// 派发按 id 分支内联（v0 无闭包——任务体映射以 if/else 链表达；
// struct 按值入参会移动，故量子体内联在持有 s 的主循环内）。
// 全程安全子集：零 unsafe、零裸指针。

struct Scheduler {
    ready: Array[Int, 9], // 就绪队列（任务 id；seed 3 + 至多 6 次回队）
    head: Int,            // 出队索引（单线程——普通 Int）
    tail: Int,            // 入队索引
    t1: Int,              // 任务 1 剩余量子
    t2: Int,              // 任务 2 剩余量子
    t3: Int,              // 任务 3 剩余量子
    done: shared[Atomic[Int]], // 已完成量子计数（跨语句共享观察）
}

fn main() -> Int {
    let s = Scheduler.new(Array.zeroed(9), 0, 0, 3, 3, 3, Atomic.new(0));
    // seed 就绪队列：任务 0/1/2
    s.ready[0] = 0;
    s.ready[1] = 1;
    s.ready[2] = 2;
    // 主循环：round-robin 派发直到 9 个量子全部完成
    while (s.done.load(Order.SeqCst) < 9) {
        let id = s.ready[s.head];
        s.head = s.head + 1;
        if (id == 0) {
            s.t1 = s.t1 - 1;
            s.done.fetch_add(1, Order.SeqCst);
            if (s.t1 > 0) { s.ready[s.tail] = 0; s.tail = s.tail + 1; }
        } else if (id == 1) {
            s.t2 = s.t2 - 1;
            s.done.fetch_add(1, Order.SeqCst);
            if (s.t2 > 0) { s.ready[s.tail] = 1; s.tail = s.tail + 1; }
        } else {
            s.t3 = s.t3 - 1;
            s.done.fetch_add(1, Order.SeqCst);
            if (s.t3 > 0) { s.ready[s.tail] = 2; s.tail = s.tail + 1; }
        }
    }
    // done == 9：三个任务各 3 个量子全部跑完（round-robin 公平）
    s.done.load(Order.SeqCst)
}
