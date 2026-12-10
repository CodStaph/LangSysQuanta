// Dossier P-B / accept — 无锁队列试点（SPSC 环：原子索引 RMW 同步）。
// Target: 00 §9 冻结面（R6/R8 原子序＋共享可见性）；SD4（08 §1 试点一）。
// Status: checker ACCEPT（安全子集目标形态——零 unsafe 原语）＋
// F0 解释器原子序/共享可见性模拟走通（差分 agree 面）。
//
// 试点形态：head/tail 为 shared[Atomic[Int]] 单元格；入队经
// tail.fetch_add（读-改-写原子保留槽位）写数据，出队经 head.fetch_add
// 消费。单线程模拟：RMW 返回旧值（槽位号），单元格经共享可变模型
// （Rc<RefCell>）对所有别名可见——即「共享可见性」的运行时镜像。
// 顺序面（Order.SeqCst）静态门在 eff(Atomic)（R6），运行期等价。
// 队体 buf 为普通本地数组（只有索引单元格跨共享边界）。
//
// 试金石结论（S0″ 验证面）：无锁队列在 L-Sys 安全子集内可表达——
// unsafe-surface 种类数 0，与安全 Rust 参照（tests/gs1/rust-ref/
// lockfree.rs）同级；R6 原子面（fetch_add 等方法）＋解释器原子序
// 模拟为系统级语义的可执行证据。

struct Queue {
    buf: Array[Int, 4],
    head: shared[Atomic[Int]],
    tail: shared[Atomic[Int]],
}

fn main() -> Int {
    let q = Queue.new(Array.zeroed(4), Atomic.new(0), Atomic.new(0));
    // producer: reserve slot via RMW on tail, publish data
    let s0 = q.tail.fetch_add(1, Order.SeqCst);
    q.buf[s0] = 10;
    let s1 = q.tail.fetch_add(1, Order.SeqCst);
    q.buf[s1] = 20;
    let s2 = q.tail.fetch_add(1, Order.SeqCst);
    q.buf[s2] = 30;
    let s3 = q.tail.fetch_add(1, Order.SeqCst);
    q.buf[s3] = 40;
    // consumer: consume slot via RMW on head, read data
    let h0 = q.head.fetch_add(1, Order.SeqCst);
    let d0 = q.buf[h0];
    let h1 = q.head.fetch_add(1, Order.SeqCst);
    let d1 = q.buf[h1];
    let h2 = q.head.fetch_add(1, Order.SeqCst);
    let d2 = q.buf[h2];
    let h3 = q.head.fetch_add(1, Order.SeqCst);
    let d3 = q.buf[h3];
    // FIFO 校验：加权和 10*1+20*2+30*3+40*4 = 300；元素和 100。
    // 返回 0 = 顺序与数值全对（差分 ok:Int 且值为 0）。
    let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    let total = d0 + d1 + d2 + d3;
    (weighted - 300) + (total - 100)
}
