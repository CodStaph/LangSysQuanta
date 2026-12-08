// A-11 positive: the same kernel-profile value with an explicit `drop`
// is legal — `drop a;` moves the binding out of the implicit-drop scan.
// (Files without `profile kernel;` may implicitly drop freely; the
// whole existing accept corpus is that positive face.)
profile kernel;

fn ok() -> Int {
    let a: Alloc[Region] = heap.allocator();
    drop a;
    0
}
