// tests/codegen/recursion.ls - S2-4: the static stack analysis test.
// A directly-recursive fn WITH #[recursion(bound)]: the codegen emits
// the depth guard (the bound's runtime face). The guard test (the
// refusal) is the negative face - refused at the codegen level.

#[recursion(bound = 64)]
fn count_down(n: Int) -> Int {
    if n > 0 { count_down(n - 1) } else { 0 }
}

fn main() -> Int {
    count_down(3)
}
