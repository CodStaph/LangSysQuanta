//! rust-ref/scheduler-priority.rs — the scheduler maintenance variant
//! (S4-5): the base round-robin scheduler + priority preemption (a
//! high-priority task preempts a low one at the tick boundary).

struct Task {
    name: &'static str,
    prio: i32, // the maintenance field: 0 = low, 1 = high
    remaining: i32,
    done: bool,
}

/// the scheduler: each tick the highest-priority non-done task runs
fn run_tick(tasks: &mut [Task]) -> Option<&'static str> {
    let best = tasks
        .iter()
        .filter(|t| !t.done)
        .max_by_key(|t| t.prio)
        .map(|t| t.name)?;
    // find the index again (borrow rules: match on the slice)
    let idx = tasks.iter().position(|t| !t.done && t.name == best).unwrap();
    tasks[idx].remaining -= 1;
    if tasks[idx].remaining <= 0 {
        tasks[idx].done = true;
    }
    Some(best)
}

fn main() {
    let mut tasks = vec![
        Task { name: "low", prio: 0, remaining: 2, done: false },
        Task { name: "high", prio: 1, remaining: 1, done: false },
        Task { name: "mid", prio: 0, remaining: 1, done: false },
    ];
    let mut order = Vec::new();
    while let Some(who) = run_tick(&mut tasks) {
        order.push(who);
    }
    // priority order: high first, then the low pair, then mid
    let want = ["high", "low", "low", "mid"];
    if order.len() != 4 || order != want {
        std::process::exit(2);
    }
}
