// Positive: Buffer allocation within the arena budget with declared Alloc.
fn f() -> Int eff(Alloc) {
    let b: Buffer[Int] = Buffer.new[Int](2, heap);
    b.push(1);
    return b.len;
}
