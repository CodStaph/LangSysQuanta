// ls-ref/scheduler-priority.ls — scheduler maintenance (priority edge).
// Completion contract follows the c-ref maintenance variant: rc 0 on
// success (the base variant's task-code 9 stays a base-only face).
struct Scheduler {
    head: Int, tail: Int, t1: Int, t2: Int, t3: Int, done: Int, prio: Int,
}

fn main() -> Int {
    let s: Scheduler;
    s.head = 0; s.tail = 3; s.t1 = 3; s.t2 = 3; s.t3 = 3; s.done = 0; s.prio = 0;
    while s.done < 9 {
        if s.head == s.tail { return 2; }
        let id = s.head % 3;
        s.head = s.head + 1;
        if id == 0 {
            s.t1 = s.t1 - 1; s.done = s.done + 1;
            if s.t1 > 0 { s.tail = s.tail + 1; }
        } else if id == 1 {
            s.t2 = s.t2 - 1; s.done = s.done + 1;
            if s.t2 > 0 { s.tail = s.tail + 1; }
        } else {
            s.t3 = s.t3 - 1; s.done = s.done + 1;
            if s.t3 > 0 { s.tail = s.tail + 1; }
        }
    }
    if s.done != 9 { return 3; }
    let g = 0;
    while g < 100 {
        let s2: Scheduler;
        s2.head = 0; s2.tail = 3; s2.t1 = 3; s2.t2 = 3; s2.t3 = 3; s2.done = 0; s2.prio = 0;
        while s2.done < 9 {
            if s2.head == s2.tail { return 4; }
            let id = s2.head % 3;
            s2.head = s2.head + 1;
            if id == 0 {
                s2.t1 = s2.t1 - 1; s2.done = s2.done + 1;
                if s2.t1 > 0 { s2.tail = s2.tail + 1; }
            } else if id == 1 {
                s2.t2 = s2.t2 - 1; s2.done = s2.done + 1;
                if s2.t2 > 0 { s2.tail = s2.tail + 1; }
            } else {
                s2.t3 = s2.t3 - 1; s2.done = s2.done + 1;
                if s2.t3 > 0 { s2.tail = s2.tail + 1; }
            }
        }
        g = g + 1;
    }
    return 0;
}
