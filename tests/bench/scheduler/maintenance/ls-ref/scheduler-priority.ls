// ls-ref/scheduler-priority.ls — the scheduler maintenance variant
// (R6: the equal-work rewrite): the base scheduler + priority
// preemption. Same state machine as c-ref/scheduler-priority.c:
// every tick scans the task table for the highest-priority non-done
// task (strict `>` keeps the FIRST on ties — the 0.5.0 fix parity),
// decrements its remaining, records who ran, marks done at zero.
// The run-order assertion rides E1's Str equality (the C's strcmp
// face) through an id->name mapping (SAFE-SUBSET has no Str arrays —
// the ids carry order; names materialize at the compares, the same
// four string comparisons as the C).
// Exit codes match the C contract: 0=ok, 2=tick count, 3=run order.
fn name_of(id: Int) -> Str {
    if id == 0 { return "low"; }
    if id == 1 { return "high"; }
    return "mid";
}

// one tick: run the highest-priority non-done task; 0 when all done
fn run_tick(prio: Array[Int, 3], rem: Array[Int, 3], done: Array[Int, 3], order: Array[Int, 8], n: Array[Int, 1]) -> Int {
    let best: Int = -1;
    let i: Int = 0;
    while i < 3 {
        if done[i] == 0 {
            if best < 0 || prio[i] > prio[best] { best = i; }
        }
        i = i + 1;
    }
    if best < 0 { return 0; }
    rem[best] = rem[best] - 1;
    order[n[0]] = best;
    n[0] = n[0] + 1;
    if rem[best] <= 0 { done[best] = 1; }
    return 1;
}

fn main() -> Int {
    // tasks: {low, prio 0, rem 2}, {high, prio 1, rem 1}, {mid, prio 0, rem 1}
    let prio: Array[Int, 3] = Array.zeroed(3);
    let rem: Array[Int, 3] = Array.zeroed(3);
    let done: Array[Int, 3] = Array.zeroed(3);
    prio[0] = 0; prio[1] = 1; prio[2] = 0;
    rem[0] = 2; rem[1] = 1; rem[2] = 1;
    let order: Array[Int, 8] = Array.zeroed(8);
    let n: Array[Int, 1] = Array.zeroed(1);
    // (the c-ref's fixed-size order buffer only records the first 8
    // ticks — n keeps counting past it; the run here is 4 ticks)
    while run_tick(prio, rem, done, order, n) == 1 {
    }
    // priority order: high first, then the low pair, then mid
    if n[0] != 4 { return 2; }
    if name_of(order[0]) != "high" { return 3; }
    if name_of(order[1]) != "low" { return 3; }
    if name_of(order[2]) != "low" { return 3; }
    if name_of(order[3]) != "mid" { return 3; }
    return 0;
}
