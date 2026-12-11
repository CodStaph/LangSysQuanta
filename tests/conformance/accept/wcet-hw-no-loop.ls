// Positive: a hardware-effect function WITHOUT a loop - the WCET
// co-occurrence face accepts (REQ-040, S1-2).
#[nondet]
fn tick() -> Int eff(Hw) {
    0
}

fn main() -> Int {
    0
}
