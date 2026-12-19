// alloc-new.ls — Alloc.alloc codegen (E3 positive)
// Exit codes: 0=ok, 2=alloc fail
fn main() -> Int {
    region A {
        let a: Alloc[Region] = A.allocator();
        let p: box[Int] = a.alloc(0);
        if p == 0 { return 2; }
        return 0;
    }
}
