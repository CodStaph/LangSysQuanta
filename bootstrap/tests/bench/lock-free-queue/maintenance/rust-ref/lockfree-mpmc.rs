//! rust-ref/lockfree-mpmc.rs — the lock-free-queue maintenance variant
//! (S4-5): the base SPSC ring + a multi-producer face (a ticket per
//! producer - the maintenance task scales the queue to MPMC).

use std::sync::atomic::{AtomicU64, Ordering};

struct Mpmc {
    buf: std::cell::RefCell<[u64; 8]>,
    head: AtomicU64,             // consumer
    tail: [AtomicU64; 2],        // per-producer tails
}

impl Mpmc {
    fn new() -> Self {
        Mpmc {
            buf: std::cell::RefCell::new([0; 8]),
            head: AtomicU64::new(0),
            tail: [AtomicU64::new(0), AtomicU64::new(0)],
        }
    }

    fn push(&self, prod: usize, v: u64) {
        let slot = self.tail[prod].fetch_add(1, Ordering::SeqCst);
        self.buf.borrow_mut()[(slot % 8) as usize] = v;
    }

    fn pop(&self) -> u64 {
        let slot = self.head.fetch_add(1, Ordering::SeqCst);
        self.buf.borrow()[(slot % 8) as usize]
    }
}

fn main() {
    let q = Mpmc::new();
    // two producers interleave
    q.push(0, 100);
    q.push(1, 200);
    q.push(0, 300);
    q.push(1, 400);
    let d0 = q.pop();
    let d1 = q.pop();
    let d2 = q.pop();
    let d3 = q.pop();
    if d0 != 100 || d1 != 200 || d2 != 300 || d3 != 400 {
        std::process::exit(2);
    }
}
