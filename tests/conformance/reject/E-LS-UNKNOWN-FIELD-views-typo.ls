// EXPECT: E-LS-UNKNOWN-FIELD
// Negative (views pilot twin): typo in a view-node field.
struct Node { base: Int, len: Int }
fn f(v: Node) -> Int {
    return v.lenght;
}
