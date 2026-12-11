// EXPECT-WARN: W-LS-WCET
// Warning: a hardware-effect function containing a loop - the
// worst-case bound (stack / interrupt latency, 00 ﾧ1245: MMIO
// volatile counts + interrupt-masked intervals) is not statically
// computable; the co-occurrence warns (REQ-040, S1-2). rc=0
// (reported); the loop-free twin accepts.
#[nondet]
fn poll() -> Int eff(Hw) {
    let mut sum = 0;
    let mut i = 0;
    while (i < 4) {
        sum = sum + i;
        i = i + 1
    }
    sum
}

fn main() -> Int {
    0
}
