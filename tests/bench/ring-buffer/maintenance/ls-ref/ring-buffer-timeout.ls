// ls-ref/ring-buffer-timeout.ls — the ring-buffer maintenance variant
// (R6: the equal-work rewrite): the base SPSC ring + a pop-with-
// timeout face. Same state machine as c-ref/ring-buffer-timeout.c:
// the deadline check (atomic head load) before the pop RMW, the
// two due elements and the one past-deadline -1. No 100k loop here —
// the C maintenance variant is the fixed-scale face.
// Exit codes match the C contract: 0=ok, 2=value mismatch.
fn rb_push(buf: Array[Int, 4], tail: shared[Atomic[Int]], v: Int) -> Int {
    let slot: Int = tail.fetch_add(1, Order.SeqCst);
    buf[slot % 4] = v;
    return slot;
}

// pop with timeout: -1 when the head already reached the deadline
// (the c-ref's `now` argument is carried for signature parity and is
// unused there too — the deadline field is the whole check)
fn rb_pop_timed(buf: Array[Int, 4], head: shared[Atomic[Int]], now: Int, deadline: Int) -> Int {
    if head.load(Order.SeqCst) >= deadline { return -1; }
    let slot: Int = head.fetch_add(1, Order.SeqCst);
    return buf[slot % 4];
}

fn main() -> Int {
    let buf: Array[Int, 4] = Array.zeroed(4);
    let head = Atomic.new(0);
    let tail = Atomic.new(0);
    let deadline: Int = 2;  // two elements are due (the c-ref's q.deadline)
    rb_push(buf, tail, 10);
    rb_push(buf, tail, 20);
    let a: Int = rb_pop_timed(buf, head, 1, deadline);
    let b: Int = rb_pop_timed(buf, head, 2, deadline);
    let c: Int = rb_pop_timed(buf, head, 3, deadline);  // past the deadline
    if a != 10 || b != 20 || c != -1 { return 2; }
    return 0;
}
