// Positive: the same hardware-effect function WITH #[nondet] marking -
// nondeterminism made explicit (REQ-036, S1-2).
#[nondet]
fn tick() -> U8 eff(Hw) {
    0
}

fn main() -> Int {
    0
}
