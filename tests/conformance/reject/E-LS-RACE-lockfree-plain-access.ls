// EXPECT: E-LS-TYPE
// Negative: lock-free pilot boundary - plain access to a shared
// atomic cell (bypassing the load/store/fetch_* atomic methods)
// is a data race under R6 (SD4, 08 s1 pilot one; the twin of
// dossiers/lockfree/reject.ls at the machine-checked face).
struct Queue {
    buf: Array[Int, 4],
    head: shared[Atomic[Int]],
    tail: shared[Atomic[Int]],
}

fn main() -> Int {
    let q = Queue.new(Array.zeroed(4), Atomic.new(0), Atomic.new(0));
    let leaked = q.head;
    leaked + 0
}
