// EXPECT-WARN: W-LS-NONDET
// Warning: a hardware-effect function (Hw) without #[nondet] marking -
// implicit nondeterminism (00 ﾧ1211: time/random/hardware must be
// marked + effects explicit; REQ-036, S1-2). rc=0 (reported); the
// marked twin accepts.
fn tick() -> U8 eff(Hw) {
    0
}

fn main() -> Int {
    0
}
