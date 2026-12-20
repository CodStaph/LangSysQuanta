// ls-ref/fannkuch-maxflip.ls — the fannkuch maintenance variant (CLBG
// anchor port): base enumeration + max-flip tracking (the Pfannkuchen
// segment of fannkuch-redux — the maximum flip count over all
// eligible permutations, and the lexicographic position where it is
// first reached). Equal work to c-ref/fannkuch-maxflip.c and
// rust-ref/fannkuch-maxflip.rs: same algorithm, same N, same
// assertions.
// Exit codes: 0=ok, 2=checksum mismatch, 3=maxflips mismatch,
// 4=max position mismatch.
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
// the maintenance face: out[0] = maxflips, out[1] = its first position
fn fannkuch(perm: Array[Int, 16], perm1: Array[Int, 16], out: Array[Int, 2]) -> Int {
    let i: Int = 0;
    while i < 8 {
        perm1[i] = i;
        i = i + 1;
    }
    let checksum: Int = 0;
    let permCount: Int = 0;
    let maxflips: Int = 0;
    let maxAt: Int = -1;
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
            // the maintenance feature: max-flip tracking
            if flips > maxflips {
                maxflips = flips;
                maxAt = permCount;
            }
        }
        permCount = permCount + 1;
        if next_perm(perm1, 8) == 0 { done = 1; }
    }
    out[0] = maxflips;
    out[1] = maxAt;
    return checksum;
}
fn main() -> Int {
    let perm: Array[Int, 16] = Array.zeroed(16);
    let perm1: Array[Int, 16] = Array.zeroed(16);
    let out: Array[Int, 2] = Array.zeroed(2);
    let checksum: Int = fannkuch(perm, perm1, out);
    if checksum != -23228 { return 2; }
    // maxflips(8) = Pfannkuchen(8) = 22 — the CLBG reference value
    if out[0] != 22 { return 3; }
    // first reached at lexicographic position 25652
    if out[1] != 25652 { return 4; }
    return 0;
}
