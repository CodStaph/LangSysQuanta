//! rust-ref/slab-growth.rs — the allocator maintenance variant (S4-5):
//! the base slab + a growth feature (realloc semantics: a new bigger
//! pool, contents copied, the old freed).

struct Node {
    next: Option<Box<Node>>,
    obj: [u8; 16],
}

struct Slab {
    freelist: Option<Box<Node>>,
    used: usize,
    grown: bool,
}

impl Slab {
    fn new() -> Self {
        let mut s = Slab {
            freelist: None,
            used: 0,
            grown: false,
        };
        for _ in 0..8 {
            let n = Box::new(Node {
                next: s.freelist.take(),
                obj: [0; 16],
            });
            s.freelist = Some(n);
        }
        s
    }

    fn alloc(&mut self) -> Option<*mut [u8; 16]> {
        let mut boxed = self.freelist.take()?;
        // detach the rest of the chain before surrendering the box to
        // the caller (the original leaked the tail - one alloc killed
        // the whole freelist)
        self.freelist = boxed.next.take();
        self.used += 1;
        Some(Box::into_raw(boxed) as *mut [u8; 16])
    }

    /// the maintenance face: grow doubles the pool
    fn grow(&mut self) -> i32 {
        if self.grown {
            return -1;
        }
        self.grown = true;
        for _ in 0..8 {
            let n = Box::new(Node {
                next: self.freelist.take(),
                obj: [0; 16],
            });
            self.freelist = Some(n);
        }
        0
    }

    fn free(&mut self, p: *mut [u8; 16]) {
        if p.is_null() {
            return;
        }
        let mut n = unsafe { Box::from_raw(p as *mut Node) };
        self.used = self.used.saturating_sub(1);
        n.next = self.freelist.take();
        self.freelist = Some(n);
    }
}

fn main() {
    let mut s = Slab::new();
    let mut ptrs = Vec::new();
    for i in 0..8u8 {
        let p = s.alloc().expect("alloc");
        unsafe {
            // raw-pointer write without an implicit autoref (rustc 1.99
            // denies method calls on a raw-deref receiver)
            *p = [i; 16];
        }
        ptrs.push(p);
    }
    if s.alloc().is_some() {
        std::process::exit(3);
    }
    if s.grow() != 0 {
        std::process::exit(4);
    }
    let big = s.alloc().expect("post-grow alloc");
    unsafe {
        let mut written = [0u8; 16];
        written[..7].copy_from_slice(b"growth\0");
        *big = written;
    }
    for p in ptrs {
        s.free(p);
    }
    s.free(big);
    if s.used != 0 {
        std::process::exit(6);
    }
}
