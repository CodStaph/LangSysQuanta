// ls-ref/slab-growth.ls — the allocator maintenance variant (E9/R5:
// the equal-work rewrite): base slab + growth (a second spliced
// pool). Same state machine as c-ref/slab-growth.c: the 8-node chain
// build, 8 pattern-store allocs, the exhaustion check, the growth
// splice (8 more nodes chained in front), the post-grow alloc + the
// payload store, free-all, used==0. The safe subset's faces: slot
// ids 0..7 are the base pool and 8..15 the grown pool (the two C
// Node blocks), ONE link array carries the whole freelist (the
// intrusive chain), the object payload is one Int cell per slot.
// Exit codes align with the C contract: 0=ok, 2=alloc fail (init),
// 3=not exhausted, 4=grow fail, 5=post-grow alloc fail, 6=used!=0.
fn slab_init(next: Array[Int, 16], st: Array[Int, 3]) -> Int {
    let head: Int = -1;
    let idx: Int = 7;
    while idx >= 0 {
        next[idx] = head; // the base pool chain (slots 7..0)
        head = idx;
        idx = idx - 1;
    }
    st[0] = head;
    st[1] = 0;
    st[2] = 0;
    return 0;
}

fn slab_alloc(next: Array[Int, 16], st: Array[Int, 3]) -> Int {
    let head: Int = st[0];
    if head == -1 { return -1; }
    st[0] = next[head]; // the intrusive link read
    st[1] = st[1] + 1;
    return head;
}

// the maintenance face: grow doubles the pool — the second block's
// nodes splice in FRONT of the (exhausted) freelist; live objects
// keep their slots (the C/c-ref splices &s->extra, the rust-ref
// appends to the Box chain)
fn slab_grow(next: Array[Int, 16], st: Array[Int, 3]) -> Int {
    if st[2] == 1 { return -1; }
    let idx: Int = 15;
    while idx >= 8 {
        next[idx] = st[0]; // the grown pool splice (slots 15..8)
        st[0] = idx;
        idx = idx - 1;
    }
    st[2] = 1;
    return 0;
}

fn slab_free(next: Array[Int, 16], st: Array[Int, 3], p: Int) -> Int {
    next[p] = st[0]; // the intrusive link write
    st[0] = p;
    st[1] = st[1] - 1;
    return 0;
}

fn main() -> Int {
    let next: Array[Int, 16] = Array.zeroed(16);
    let obj: Array[Int, 16] = Array.zeroed(16);
    let st: Array[Int, 3] = Array.zeroed(3);
    if slab_init(next, st) != 0 { return 2; }
    let ptrs: Array[Int, 8] = Array.zeroed(8);
    let i: Int = 0;
    while i < 8 {
        let p: Int = slab_alloc(next, st);
        if p == -1 { return 2; }
        obj[p] = i; // the pattern store (memset's whole-object face)
        ptrs[i] = p;
        i = i + 1;
    }
    if slab_alloc(next, st) != -1 { return 3; } // exhausted
    if slab_grow(next, st) != 0 { return 4; }
    let big: Int = slab_alloc(next, st);
    if big == -1 { return 5; } // the growth face: an object after grow
    obj[big] = 103; // the payload store ("growth"'s leading byte)
    let k: Int = 0;
    while k < 8 {
        slab_free(next, st, ptrs[k]);
        k = k + 1;
    }
    slab_free(next, st, big);
    if st[1] != 0 { return 6; }
    return 0;
}
