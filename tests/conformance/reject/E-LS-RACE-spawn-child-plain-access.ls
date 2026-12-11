// EXPECT: E-LS-RACE
// Negative: the shared-spawn extension's discipline face (S1-5) - a
// spawned task receiving a shared cell must keep the plain-access
// discipline INSIDE the child domain: a plain (non-atomic, no live
// Guard) read of the shared cell traps E-LS-RACE there. The extension
// lets shared values cross spawn; it does not exempt the child from
// the atomic/Guard discipline (check_spawn's Shared arm + the
// check_plain_shared discipline inside the spawned body).
fn bump_plain(cell: shared[Atomic[Int]]) eff(Spawn) {
    let _x = cell;                  // plain read: no atomic op, no Guard
}

fn main() -> Int eff(Spawn) {
    let cell = Atomic.new(0);
    let h = spawn bump_plain(cell);
    join(h);
    0
}
