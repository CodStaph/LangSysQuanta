// Dossier P-B / reject — 试点负例：无锁尝试越 R6 门（plain 访问
// shared 原子单元格——缺原子方法即数据竞争，E-LS-RACE）。
// Target: 00 §5.7/R6（R6-atom: atomicOp(E) ∨ (lockCtx(E) ∧ rankOk(E)）；
// S16: op ∈ {load, store, rmw}，ord legal ⇒ may step）。
// Status: checker REJECT（E-LS-RACE）；解释器无此静态规则（static-gap
// 家族，同 E-LS-ATTR/E-LS-ABI 声明面负例）。

struct Queue {
    buf: Array[Int, 4],
    head: shared[Atomic[Int]],
    tail: shared[Atomic[Int]],
}

fn main() -> Int {
    let q = Queue.new(Array.zeroed(4), Atomic.new(0), Atomic.new(0));
    // 错误形态：直接读 shared[Atomic[Int]] 单元格（绕开 load/store
    // 原子方法）——R6 要求原子操作或 live Guard。
    let leaked = q.head;
    leaked + 0
}
