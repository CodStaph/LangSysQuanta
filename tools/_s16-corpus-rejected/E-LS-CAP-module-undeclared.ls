// EXPECT: E-LS-CAP
// Negative: module `#[cap]` face (S1-6) - a module declares `#[cap(Unsafe)]`
// but a function in it needs `Mmio` - the module's cap set does not contain
// it (cap-context.md C-1: module caps are per-module; a function needing a
// cap the module does not declare traps E-LS-CAP at the checker face).
#[cap(Unsafe)]
module a.b;
fn f() -> Int eff(Hw) {
    let w = Mmio.new(4096, 4104);
    w.load_u8(0)
}
