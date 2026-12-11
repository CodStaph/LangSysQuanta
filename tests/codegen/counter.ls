// tests/codegen/counter.ls - S2-1 codegen pipeline test: an atomic
// counter (the lockfree stone's core vocabulary) + a branch.
fn add(c: shared[Atomic[Int]], v: Int) -> Int {
    c.fetch_add(v, Order.SeqCst)
}

fn twice(x: Int) -> Int {
    if x > 0 { add(Atomic.new(0), x) } else { 0 }
}

fn main() -> Int {
    let c = Atomic.new(0);
    twice(5)  // fetch_add returns the OLD value: twice(5) = 0
}
