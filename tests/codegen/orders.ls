// tests/codegen/orders.ls - S3-1: the full memory-order vocabulary
// (v2.2's SEQ_CST-only skeleton absorbed the order arg; S3-1 emits
// the real order into the intrinsic). Four RMWs under the four
// orders; fetch_add returns the OLD value: 0 + 10 + 30 + 60 = 100.
fn main() -> Int {
    let c = Atomic.new(0);
    let a = c.fetch_add(10, Order.Relaxed);   // old 0
    let b = c.fetch_add(20, Order.Acquire);   // old 10
    let d = c.fetch_add(30, Order.Release);   // old 20
    let e = c.fetch_add(40, Order.SeqCst);    // old 30
    a + b + d + e
}
