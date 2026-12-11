// Positive: low unsafe density (1 of 4 functions) - within the v0
// budget (REQ-037, S1-2).
fn raw_load(p: rawptr[U8]) -> U8 {
    unsafe { *p }
}

fn twice(n: Int) -> Int {
    n + n
}

fn square(n: Int) -> Int {
    n * n
}

fn main() -> Int {
    0
}
