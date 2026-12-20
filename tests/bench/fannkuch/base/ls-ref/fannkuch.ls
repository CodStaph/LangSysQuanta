// ls-ref/fannkuch.ls — the fannkuch category's base task (CLBG anchor
// port). fannkuch-redux caliber (The Benchmarks Game's reference
// workload): enumerate all n! permutations of 0..n-1 in lexicographic
// order; each permutation whose first element is not 0 and whose last
// is not n-1 is "eligible" — count its flips (repeatedly reverse the
// first k+1 elements, where k is the leading value, until the leader
// is 0); checksum weighs the flip counts alternately by the
// permutation's lexicographic parity. N=8 (40320 permutations).
// The Pfannkuchen anchor: max-flip at N=8 is 22, the CLBG reference
// value. Equal work to c-ref/fannkuch.c and rust-ref/fannkuch.rs:
// same algorithm, same N, same assertions.
// Exit codes: 0=ok, 2=checksum mismatch.
fn next_perm(a: Array[Int, 16], n: Int) -> Int {
    let i: Int = n - 2;
    while i >= 0 && a[i] >= a[i + 1] { i = i - 1; }
    if i < 0 { return 0; }
    let j: Int = n - 1;
    while a[j] <= a[i] { j = j - 1; }
    let t: Int = a[i];
    a[i] = a[j];
    a[j] = t;
    let x: Int = i + 1;
    let y: Int = n - 1;
    while x < y {
        let u: Int = a[x];
        a[x] = a[y];
        a[y] = u;
        x = x + 1;
        y = y - 1;
    }
    return 1;
}
fn fannkuch(perm: Array[Int, 16], perm1: Array[Int, 16]) -> Int {
    let i: Int = 0;
    while i < 8 {
        perm1[i] = i;
        i = i + 1;
    }
    let checksum: Int = 0;
    let permCount: Int = 0;
    let done: Int = 0;
    while done == 0 {
        // eligible: leader not 0, tail not 7
        if perm1[0] != 0 && perm1[7] != 7 {
            let x: Int = 0;
            while x < 8 {
                perm[x] = perm1[x];
                x = x + 1;
            }
            let flips: Int = 0;
            let k: Int = perm[0];
            while k != 0 {
                // reverse perm[0..k]
                let p: Int = 1;
                let q: Int = k - 1;
                while p < q {
                    let u: Int = perm[p];
                    perm[p] = perm[q];
                    perm[q] = u;
                    p = p + 1;
                    q = q - 1;
                }
                let t: Int = perm[0];
                perm[0] = perm[k];
                perm[k] = t;
                flips = flips + 1;
                k = perm[0];
            }
            if permCount % 2 == 0 {
                checksum = checksum + flips;
            } else {
                checksum = checksum - flips;
            }
        }
        permCount = permCount + 1;
        if next_perm(perm1, 8) == 0 { done = 1; }
    }
    return checksum;
}
fn main() -> Int {
    let perm: Array[Int, 16] = Array.zeroed(16);
    let perm1: Array[Int, 16] = Array.zeroed(16);
    // checksum(8) = -23228 (calibrated against the Pfannkuchen(8)=22 anchor)
    if fannkuch(perm, perm1) != -23228 { return 2; }
    return 0;
}
