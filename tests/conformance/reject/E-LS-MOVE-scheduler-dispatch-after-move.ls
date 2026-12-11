// EXPECT: E-LS-MOVE
// Negative: scheduler dispatch face - a task block passed by value to
// the dispatch function and then used as a field METHOD receiver
// afterwards (move semantics; SD9, 08 s1 follow-up face - the twin of
// dossiers/scheduler/reject.ls at the machine-checked face).
struct TaskBlock {
    quota: Int,
    cell: shared[Atomic[Int]],
}

fn dispatch(tb: TaskBlock, pad: Int) -> Int {
    tb.quota + tb.cell.load(Order.SeqCst) + pad
}

fn main() -> Int {
    let tb = TaskBlock.new(3, Atomic.new(0));
    dispatch(tb, 0);
    tb.cell.load(Order.SeqCst)
}
