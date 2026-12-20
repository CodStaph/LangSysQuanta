// ls-ref/slab.ls — slab allocator (E9/R5: the equal-work rewrite).
// Equal work to c-ref/slab.c: the same intrusive-freelist state
// machine — a 64-slot chain build (64 link writes), 1000 alloc/free
// rounds (freelist pop read + one object store + freelist push
// write), fill to capacity, free-all, used==0. The safe subset's
// faces: the freelist is an index array (next[i] = the next free
// slot, -1 = NULL), the object payload is one Int cell per slot
// (the rust-ref's whole-object store caliber), and the slab state
// (head/used) rides a 2-cell array the functions mutate in place
// (the C pointer-to-struct face).
// Exit codes align with the C contract: 0=ok, 2=new fail, 3=alloc
// fail, 4=not full, 5=used!=0.
fn build_free_list(next: Array[Int, 64]) -> Int {
    let head: Int = -1;
    let idx: Int = 63;
    while idx >= 0 {
        next[idx] = head; // the intrusive link write
        head = idx;
        idx = idx - 1;
    }
    return head;
}

fn slab_new(next: Array[Int, 64], st: Array[Int, 2]) -> Int {
    if 4096 % 64 != 0 || 4096 > 4096 { return 0; }
    st[0] = build_free_list(next);
    st[1] = 0;
    return 1;
}

fn slab_alloc(next: Array[Int, 64], st: Array[Int, 2]) -> Int {
    let head: Int = st[0];
    if head == -1 { return -1; }
    st[0] = next[head]; // the intrusive link read
    st[1] = st[1] + 1;
    return head;
}

fn slab_free(next: Array[Int, 64], st: Array[Int, 2], p: Int) -> Int {
    next[p] = st[0]; // the intrusive link write
    st[0] = p;
    st[1] = st[1] - 1;
    return 0;
}

fn main() -> Int {
    let next: Array[Int, 64] = Array.zeroed(64);
    let mem: Array[Int, 64] = Array.zeroed(64);
    let st: Array[Int, 2] = Array.zeroed(2);
    if slab_new(next, st) != 1 { return 2; }
    // equal work: 1000 alloc/free rounds (the c-ref scale)
    let i: Int = 0;
    let p: Int = 0;
    while i < 1000 {
        p = slab_alloc(next, st);
        if p == -1 { return 3; }
        mem[p] = i; // the object store (the first cell)
        slab_free(next, st, p);
        i = i + 1;
    }
    // the fill-to-capacity face: alloc to exhaustion — break on the
    // -1 sentinel, the c-ref's break-on-NULL face (the F1 checker fix
    // restored this shape; the E9 batch's break-free restructure was
    // the defect workaround, and the reachable-state work profile is
    // identical: 64 pops, 64 stores, the same rc contract)
    let ptrs: Array[Int, 64] = Array.zeroed(64);
    let n: Int = 0;
    let j: Int = 0;
    while j < 64 {
        p = slab_alloc(next, st);
        if p == -1 { break; }
        ptrs[j] = p;
        n = n + 1;
        j = j + 1;
    }
    if n != 64 { return 4; }
    let k: Int = 0;
    while k < n {
        slab_free(next, st, ptrs[k]);
        k = k + 1;
    }
    if st[1] != 0 { return 5; }
    return 0;
}
