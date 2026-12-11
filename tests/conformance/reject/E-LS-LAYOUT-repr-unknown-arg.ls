// EXPECT: E-LS-LAYOUT
// Negative: #[repr] with an argument outside the frozen vocabulary
// (C / packed / align) — a layout/ABI mismatch (REQ-012, S1-1).
#[repr(Bad)]
struct S {
    f: Int,
}

fn main() -> Int {
    0
}
