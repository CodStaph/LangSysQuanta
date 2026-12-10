// EXPECT: E-LS-ABI
// Negative: call-site binding mismatch — argument 1 of the extern
// declaration expects `Int`, the call passes `Str` (SD3, 08 §1 P-A;
// REQ-013 binding-validation site, 08 §8 裁定 1 candidate A).
extern "host" fn host_add(a: Int, b: Int) -> Int;

fn main() -> Int {
    host_add(1, "two")
}
