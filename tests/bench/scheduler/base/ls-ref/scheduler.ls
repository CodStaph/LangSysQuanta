// ls-ref/scheduler.ls — round-robin scheduler (R6: the equal-work
// rewrite). Equal work to c-ref/scheduler.c: the ready-ring drain —
// id comes from the READY QUEUE (not derived from head), the quantum
// decrements the task's remaining, one atomic done RMW per quantum,
// the unfinished task re-queues at tail. The R5 state-array face:
// st[0]=head, st[1]=tail, rem[0..2]=t1..t3, done = the atomic cell
// (the C's _Atomic done).
//
// REGISTERED C-REF DEFECT (found by this rewrite): the C ref's
// `uint64_t ready[8]` is a LINEAR queue whose tail reaches 9 on the
// 3x3 run — ready[8] is one past the array; the write lands on the
// adjacent struct field (head) and the run survives on layout luck
// (instrumented probe: OOB-WRITE tail=8, then done still reaches 9,
// rc 9). The L-Sys mirror uses a bounds-safe 12-slot linear queue
// (9 writes max, indices 0..8) — the same tick count, the same
// per-tick ops, the same rc contract; the corrupt id re-sequencing
// only the UB executes is not mirrored (SAFE-SUBSET has bounds).
// The E1-era stub skipped the queue entirely (id = head % 3).
//
// Exit codes match the C contract: 2=main deadlock, 3=done!=9,
// 4=group deadlock, 9=all groups complete (the task-code face).
fn scheduler_new(ready: Array[Int, 12], st: Array[Int, 2], rem: Array[Int, 3], done: shared[Atomic[Int]]) -> Int {
    st[0] = 0;   // head
    st[1] = 0;   // tail
    rem[0] = 3; rem[1] = 3; rem[2] = 3;
    done.store(0, Order.SeqCst);
    return 0;
}

fn scheduler_seed(ready: Array[Int, 12], st: Array[Int, 2]) -> Int {
    ready[0] = 0; ready[1] = 1; ready[2] = 2;
    st[1] = 3;
    return 0;
}

fn quantum(ready: Array[Int, 12], st: Array[Int, 2], rem: Array[Int, 3], done: shared[Atomic[Int]], id: Int) -> Int {
    rem[id] = rem[id] - 1;
    done.fetch_add(1, Order.SeqCst);
    if rem[id] > 0 {
        ready[st[1]] = id;
        st[1] = st[1] + 1;
    }
    return 0;
}

fn main() -> Int {
    let ready: Array[Int, 12] = Array.zeroed(12);
    let st: Array[Int, 2] = Array.zeroed(2);
    let rem: Array[Int, 3] = Array.zeroed(3);
    let done = Atomic.new(0);
    scheduler_new(ready, st, rem, done);
    scheduler_seed(ready, st);
    // the main loop (the c-ref's atomic-done drain; 9 quanta total)
    while done.load(Order.SeqCst) < 9 {
        if st[0] == st[1] { return 2; }   // ready queue empty = deadlock
        let id: Int = ready[st[0]];
        st[0] = st[0] + 1;
        quantum(ready, st, rem, done, id);
    }
    if done.load(Order.SeqCst) != 9 { return 3; }
    // equal work: 100 groups of the same 9-quantum schedule (the
    // c-ref's per-group fresh-state re-init rides the same functions)
    let g: Int = 0;
    while g < 100 {
        scheduler_new(ready, st, rem, done);
        scheduler_seed(ready, st);
        while done.load(Order.SeqCst) < 9 {
            if st[0] == st[1] { return 4; }
            let id2: Int = ready[st[0]];
            st[0] = st[0] + 1;
            quantum(ready, st, rem, done, id2);
        }
        g = g + 1;
    }
    return 9;
}
