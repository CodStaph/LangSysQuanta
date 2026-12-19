// tests/gs1/rust-ref/slab.rs — Rust reference implementation of the slab
// allocator dossier (dossiers/slab/accept.ls), the D-GS1-3 counterpart
// first piece for the LS-07 comparison arm.
//
// Logic mirrors the L-Sys accept.ls: build_free_list / (*head).next read /
// (*f).next write are the three audited unsafe primitives; everything else
// stays safe Rust. unsafe-surface category mapping:
//   primitive 1  build_free_list  -> raw deref write in init loop
//   primitive 2  ptr_read         -> (*head).next
//   primitive 3  ptr_write        -> (*f).next = self.free
// This file is reference material (not a test subject); the crate is
// doubles as a runnable bin (the S4-5 four-arm runner executes it via
//   rustc --edition 2021 slab.rs
// and expects the same exit codes as c-ref/slab.c).
use std::ptr;

const OBJ: usize = 64;
const MAX_BYTES: usize = 4096;

#[repr(C)]
struct Free {
    next: *mut Free,
}

#[repr(C)]
pub struct Slab {
    base: *mut u8,
    cap: usize,
    free: *mut Free,
    used: usize,
}

impl Slab {
    // audited primitive 1: build the intrusive free list over raw memory
    unsafe fn build_free_list(mem: *mut u8, cap: usize) -> *mut Free {
        let mut head: *mut Free = ptr::null_mut();
        let mut off = cap;
        while off >= OBJ {
            off -= OBJ;
            let slot = mem.add(off) as *mut Free;
            unsafe {
                (*slot).next = head;                     // deref-write
            }
            head = slot;
        }
        head
    }

    pub fn new(mem: *mut u8, cap: usize) -> Result<Slab, ()> {
        if cap % OBJ != 0 || cap > MAX_BYTES {
            return Err(());
        }
        let free = unsafe { Self::build_free_list(mem, cap) };
        Ok(Slab { base: mem, cap, free, used: 0 })
    }

    pub fn alloc(&mut self) -> Option<*mut u8> {
        let head = self.free;
        if head.is_null() {
            return None;
        }
        unsafe {
            self.free = (*head).next;                    // audited primitive 2
        }
        self.used += 1;
        Some(head as *mut u8)
    }

    pub fn free(&mut self, p: *mut u8) -> Result<(), ()> {
        if p.is_null() {
            return Err(());
        }
        unsafe {
            let f = p as *mut Free;
            (*f).next = self.free;                       // audited primitive 3
            self.free = f;
        }
        self.used -= 1;
        Ok(())
    }
}

fn main() {
    // mirrors c-ref/slab.c's main: equal work (1000 alloc/free rounds),
    // then the exhausted face, then the used-balance assertion.
    // Exit codes: 2=new bad, 3=alloc empty, 4=exhaust face short,
    // 5=used!=0, 0=ok.
    let mut mem: Vec<u8> = vec![0; MAX_BYTES];
    let raw = mem.as_mut_ptr();
    let mut slab = match Slab::new(raw, MAX_BYTES) {
        Ok(s) => s,
        Err(()) => std::process::exit(2),
    };
    for i in 0..1000usize {
        let p = match slab.alloc() {
            Some(p) => p,
            None => std::process::exit(3),
        };
        unsafe {
            *p = (i & 0xff) as u8;
        }
        if slab.free(p).is_err() {
            std::process::exit(3);
        }
    }
    let mut n = 0usize;
    let mut ptrs: Vec<*mut u8> = Vec::new();
    for _ in 0..MAX_BYTES / OBJ {
        match slab.alloc() {
            Some(p) => {
                ptrs.push(p);
                n += 1;
            }
            None => break,
        }
    }
    if n != MAX_BYTES / OBJ {
        std::process::exit(4);
    }
    for p in ptrs {
        if slab.free(p).is_err() {
            std::process::exit(5);
        }
    }
    if slab.used != 0 {
        std::process::exit(5);
    }
}
