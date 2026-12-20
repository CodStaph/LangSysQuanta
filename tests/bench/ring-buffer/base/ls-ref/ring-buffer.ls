// ls-ref/ring-buffer.ls — SPSC ring buffer (R6: the equal-work rewrite).
// Equal work to c-ref/ring-buffer.c: the same state machine — a 4-slot
// body array, an atomic tail RMW per push (fetch_add hands the slot),
// an atomic head RMW per pop, body store/load through slot % 4. The
// R6 vocabulary: pointer-carried arrays (E9), shared atomic cells
// (the C's atomic_uint_fast64_t face), F1 loop control. The E1-era
// stub mirrored the four slots as struct fields with an if-chain —
// no functions, no array index, no RMW.
// Exit codes match the C contract: 0=ok, 2=FIFO fail.
fn rb_push(buf: Array[Int, 4], tail: shared[Atomic[Int]], v: Int) -> Int {
    let slot: Int = tail.fetch_add(1, Order.SeqCst);
    buf[slot % 4] = v;
    return slot;
}

fn rb_pop(buf: Array[Int, 4], head: shared[Atomic[Int]]) -> Int {
    let slot: Int = head.fetch_add(1, Order.SeqCst);
    return buf[slot % 4];
}

fn main() -> Int {
    let buf: Array[Int, 4] = Array.zeroed(4);
    let head = Atomic.new(0);
    let tail = Atomic.new(0);
    // FIFO check (the same weighted/total assertions as the c-ref)
    rb_push(buf, tail, 10);
    rb_push(buf, tail, 20);
    rb_push(buf, tail, 30);
    rb_push(buf, tail, 40);
    let d0: Int = rb_pop(buf, head);
    let d1: Int = rb_pop(buf, head);
    let d2: Int = rb_pop(buf, head);
    let d3: Int = rb_pop(buf, head);
    let weighted: Int = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    let total: Int = d0 + d1 + d2 + d3;
    if weighted != 300 || total != 100 { return 2; }
    // equal work: 100000 push/pop pairs (the c-ref's loop scale)
    let i: Int = 0;
    while i < 100000 {
        rb_push(buf, tail, i);
        rb_pop(buf, head);
        i = i + 1;
    }
    return 0;
}
