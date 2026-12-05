// EXPECT: E-LS-ALLOC
// Negative: Buffer capacity exceeds the arena budget.
fn f() -> Int eff(Alloc) {
    let b: Buffer[Int] = Buffer.new[Int](999999999, heap);
    return b.len;
}
