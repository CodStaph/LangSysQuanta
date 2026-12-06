// Positive, C-1: well-formed module capabilities - a cap set with a
// non-empty Mmio window, no forbid/cap conflict, and child knobs that
// do not loosen their parent (parent a.b inherits bounds(off) from a).
#[cap(Unsafe, Mmio[0x1000..0x1fff])]
#[bounds(off)]
module a.b;
fn f() -> Int { return 0; }
