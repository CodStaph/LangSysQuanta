// EXPECT: E-LS-DROP
// A-11: under `profile kernel;` a non-Copy owned binding still live at
// the end of the function body is an implicit drop (00 s4.9: E-LS-DROP).
profile kernel;

fn leak() -> Int {
    let a: Alloc[Region] = heap.allocator();
    0
}
