// ls-ref/lockfree-mpmc.ls — the lock-free-queue maintenance variant
// (R6: the equal-work rewrite): the multi-producer face — a SHARED
// tail ticket hands every producer its slot via fetch_add (the 0.5.0
// fix in the C ref; the same face here), an 8-slot body, one
// consumer head. Same fixed-scale run as the C maintenance variant:
// two producers interleave 4 pushes, 4 pops verify the push order —
// no 100k loop (the maintenance variant is the MPMC semantics face).
// Exit codes match the C contract: 0=ok, 2=order fail.
fn mp_push(buf: Array[Int, 8], tail: shared[Atomic[Int]], prod: Int, v: Int) -> Int {
    // the ticket comes from the shared tail (the prod id rides for
    // signature parity — the c-ref's (void)prod)
    let slot: Int = tail.fetch_add(1, Order.SeqCst);
    buf[slot % 8] = v;
    return prod;
}

fn mp_pop(buf: Array[Int, 8], head: shared[Atomic[Int]]) -> Int {
    let slot: Int = head.fetch_add(1, Order.SeqCst);
    return buf[slot % 8];
}

fn main() -> Int {
    let buf: Array[Int, 8] = Array.zeroed(8);
    let head = Atomic.new(0);
    let tail = Atomic.new(0);
    // two producers interleave (the shared-ticket handoff keeps them
    //off the same ring slot — the 0.5.0 C-ref semantics)
    mp_push(buf, tail, 0, 100);
    mp_push(buf, tail, 1, 200);
    mp_push(buf, tail, 0, 300);
    mp_push(buf, tail, 1, 400);
    let d0: Int = mp_pop(buf, head);
    let d1: Int = mp_pop(buf, head);
    let d2: Int = mp_pop(buf, head);
    let d3: Int = mp_pop(buf, head);
    // each producer's FIFO holds (100,300) and (200,400) — the union
    // in push order (the c-ref's assertion)
    if d0 != 100 || d1 != 200 || d2 != 300 || d3 != 400 { return 2; }
    return 0;
}
