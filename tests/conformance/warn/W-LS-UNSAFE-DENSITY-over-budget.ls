// EXPECT-WARN: W-LS-UNSAFE-DENSITY
// Warning: unsafe density over the v0 budget (25% of functions, from
// 4 functions up - tiny modules exempt; 00 ﾧ1518: CI counts unsafe
// primitive kinds first, density second; REQ-037, S1-2). rc=0
// (reported); the low-density twin accepts.
fn raw_load(p: rawptr[U8]) -> U8 {
    unsafe { *p }
}

fn raw_store(p: rawptr[U8], v: U8) {
    unsafe { *p = v }
}

fn raw_xor(a: rawptr[U8], b: rawptr[U8]) -> U8 {
    unsafe { *a ^ *b }
}

fn main() -> Int {
    0
}
