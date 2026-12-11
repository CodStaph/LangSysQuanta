// tests/codegen/recursion-bad.ls - S2-4 negative face: a directly-
// recursive fn WITHOUT #[recursion(bound)] - the codegen refuses
// (E-LS-RECURSION's backend face; UB-13's static stack analysis).

fn count_down(n: Int) -> Int {
    if n > 0 { count_down(n - 1) } else { 0 }
}

fn main() -> Int {
    count_down(3)
}
