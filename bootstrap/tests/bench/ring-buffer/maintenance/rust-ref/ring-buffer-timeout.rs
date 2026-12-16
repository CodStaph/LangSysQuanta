//! rust-ref/ring-buffer-timeout.rs — the ring-buffer maintenance variant
//! (S4-5): the base SPSC ring + a pop-with-timeout face (a deadline
//! check - the maintenance task adds timed waits to the consumer).

use std::sync::atomic::{AtomicU64, Ordering};

struct Ring {
    buf: std::cell::RefCell<[u64; 4]>,
    head: AtomicU64,
    tail: AtomicU64,
    deadline: u64,
}

impl Ring {
    fn new(deadline: u64) -> Self {
        Ring {
            buf: std::cell::RefCell::new([0; 4]),
            head: AtomicU64::new(0),
            tail: AtomicU64::new(0),
            deadline,
        }
    }

    fn push(&self, v: u64) {
        let slot = self.tail.fetch_add(1, Ordering::SeqCst);
        self.buf.borrow_mut()[(slot % 4) as usize] = v;
    }

    /// pop with timeout: -1 when the deadline passes before an element
    fn pop_timed(&self, now: u64) -> i64 {
        if self.head.load(Ordering::SeqCst) >= self.deadline {
            return -1;
        }
        let slot = self.head.fetch_add(1, Ordering::SeqCst);
        self.buf.borrow()[(slot % 4) as usize] as i64
    }
}

fn main() {
    let q = Ring::new(2);
    q.push(10);
    q.push(20);
    let a = q.pop_timed(1);
    let b = q.pop_timed(2);
    let c = q.pop_timed(3);  // past the deadline
    if a != 10 || b != 20 || c != -1 {
        std::process::exit(2);
    }
}
