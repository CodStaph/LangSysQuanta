// EXPECT: E-LS-BUFFER-CAP
// Negative: Buffer.push beyond the declared capacity.
fn f() -> Int eff(Alloc) {
    let b: Buffer[Int] = Buffer.new[Int](1, heap);
    b.push(1);
    b.push(2);
    return b.len;
}
