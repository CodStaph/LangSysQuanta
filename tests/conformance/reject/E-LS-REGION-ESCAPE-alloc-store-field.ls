// EXPECT: E-LS-REGION-ESCAPE
// A-17: an `Alloc[R]` handle escapes R when assigned into a field of a
// struct that lives in the function ambient — the store site, not the
// return site (return is covered by `E-LS-REGION-ESCAPE-return-ref`).
struct Holder { slot: Alloc[Region] }

fn a17_store_escape() eff(Alloc) {
    let mut h: Holder = Holder { slot: heap.allocator() };
    region R {
        let a: Alloc[Region] = R.allocator();
        h.slot = a;
    }
}
