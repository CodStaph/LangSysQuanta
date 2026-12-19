// alloc-slice.ls — Alloc.alloc_slice codegen (E3 positive)
// Exit codes: 0=ok
fn main() -> Int {
    region A {
        let a: Alloc[Region] = A.allocator();
        let p: box[Array[Int, 4]] = a.alloc(Array.zeroed());
        return 0;
    }
}
