// tests/codegen/spawn.ls - S3-1: the spawn/join codegen face (the T2
// concurrency stone's codegen twin - the run-to-completion reference
// model: each spawned task runs to completion at the spawn site; its
// result parks under a handle id; join retrieves. Two spawned bumps on
// one shared cell: fetch_add returns the old values 0 and 10; the cell
// ends at 30 (shared visibility across the task boundary - the same
// cell pointer aliases both tasks).
fn bump(cell: shared[Atomic[Int]], by: Int) -> Int {
    cell.fetch_add(by, Order.SeqCst)
}

fn spawn_tasks(cell: shared[Atomic[Int]]) -> Int eff(Spawn) {
    let h1 = spawn bump(cell, 10);   // task one: old value 0
    let h2 = spawn bump(cell, 20);   // task two: old value 10
    let r1 = join(h1);
    let r2 = join(h2);
    let _ = (r1, r2);
    cell.load(Order.SeqCst) - 30
}

fn main() -> Int eff(Spawn) {
    let cell = Atomic.new(0);
    spawn_tasks(cell);
    cell.load(Order.SeqCst)   // 30 - the shared cell's final value
}
