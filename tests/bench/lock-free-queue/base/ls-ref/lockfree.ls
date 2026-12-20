// ls-ref/lockfree.ls — SPSC lock-free queue (R6: the equal-work
// rewrite). Equal work to c-ref/lockfree.c: the same atomic slot
// handoff — enqueue fetch_adds the tail for its slot, dequeue
// fetch_adds the head, the body array stores/loads through slot % 4.
// The E1-era stub was the four-field if-chain face (no RMW at all).
// Exit codes match the C contract: 0=ok, 2=weighted fail.
fn enqueue(buf: Array[Int, 4], tail: shared[Atomic[Int]], v: Int) -> Int {
    let slot: Int = tail.fetch_add(1, Order.SeqCst);
    buf[slot % 4] = v;
    return slot;
}

fn dequeue(buf: Array[Int, 4], head: shared[Atomic[Int]]) -> Int {
    let slot: Int = head.fetch_add(1, Order.SeqCst);
    return buf[slot % 4];
}

fn main() -> Int {
    let buf: Array[Int, 4] = Array.zeroed(4);
    let head = Atomic.new(0);
    let tail = Atomic.new(0);
    // FIFO check (the same weighted assertion as the c-ref)
    enqueue(buf, tail, 10);
    enqueue(buf, tail, 20);
    enqueue(buf, tail, 30);
    enqueue(buf, tail, 40);
    let d0: Int = dequeue(buf, head);
    let d1: Int = dequeue(buf, head);
    let d2: Int = dequeue(buf, head);
    let d3: Int = dequeue(buf, head);
    let weighted: Int = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    if weighted != 300 { return 2; }
    // equal work: 100000 enqueue/dequeue pairs (the c-ref's loop scale)
    let i: Int = 0;
    while i < 100000 {
        enqueue(buf, tail, i);
        dequeue(buf, head);
        i = i + 1;
    }
    return 0;
}
