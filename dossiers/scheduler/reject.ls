// Dossier P-E / reject — 试点负例：调度器面必须尊重移动语义——任务块按值
// 传入派发函数后继续以字段方法访问（E-LS-MOVE 家族；SD9 08 §1 后续面）。
// Status: checker REJECT（E-LS-MOVE）；解释器对此静态站点无面
//（static-gap 家族）。

struct TaskBlock {
    quota: Int,
    cell: shared[Atomic[Int]],
}

// 按值派发（移动语义）——调用后 tb 不可再用
fn dispatch(tb: TaskBlock, pad: Int) -> Int {
    tb.quota + tb.cell.load(Order.SeqCst) + pad
}

fn main() -> Int {
    let tb = TaskBlock.new(3, Atomic.new(0));
    dispatch(tb, 0);
    // 移动后以字段方法访问继续使用——静态拒
    tb.cell.load(Order.SeqCst)
}
