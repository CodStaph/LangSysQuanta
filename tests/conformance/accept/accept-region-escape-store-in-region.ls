// A-17 positive (store site): a value may flow from an outer region
// (heap) into a nested one (R), and an `Alloc[R]` handle may be stored
// into a place that lives in R itself.  Only storage into a region that
// outlives the value's footprint is rejected (see the reject twin).
struct Holder { slot: Alloc[Region] }

fn a17_store_ok() eff(Alloc) {
    region R {
        let mut h: Holder = Holder { slot: heap.allocator() };
        let a: Alloc[Region] = R.allocator();
        h.slot = a;                    // OK: h lives in R, footprint {R}: R ⊑ R
        h.slot = heap.allocator();     // OK: heap outlives R (outer → nested)
    }
}
