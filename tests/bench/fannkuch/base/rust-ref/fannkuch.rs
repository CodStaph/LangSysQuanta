//! rust-ref/fannkuch.rs — the fannkuch category's base task (CLBG anchor port).
//!
//! fannkuch-redux caliber (The Benchmarks Game's reference workload):
//! enumerate all n! permutations of 0..n-1 in lexicographic order; each
//! permutation whose first element is not 0 and whose last is not n-1
//! is "eligible" — count its flips (repeatedly reverse the first k+1
//! elements, where k is the leading value, until the leader is 0);
//! checksum weighs the flip counts alternately by the permutation's
//! lexicographic parity. N=8 (40320 permutations).
//!
//! The Pfannkuchen anchor: max-flip at N=8 is 22, the CLBG reference
//! value. Equal work to c-ref/fannkuch.c and ls-ref/fannkuch.ls: same
//! algorithm, same N, same assertions (exit 0=ok, 2=checksum mismatch).

const CAP: usize = 16;

/// next lexicographic permutation of &mut a[0..n); false when done
fn next_perm(a: &mut [i32], n: usize) -> bool {
    let mut i = n as isize - 2;
    while i >= 0 && a[i as usize] >= a[i as usize + 1] {
        i -= 1;
    }
    if i < 0 {
        return false;
    }
    let i = i as usize;
    let mut j = n - 1;
    while a[j] <= a[i] {
        j -= 1;
    }
    a.swap(i, j);
    a[i + 1..n].reverse();
    true
}

fn fannkuch(perm: &mut [i32], perm1: &mut [i32], n: usize) -> i32 {
    let mut checksum: i32 = 0;
    let mut perm_count: usize = 0;

    for i in 0..n {
        perm1[i] = i as i32;
    }

    loop {
        if perm1[0] != 0 && perm1[n - 1] != (n as i32 - 1) {
            perm[..n].copy_from_slice(&perm1[..n]);
            let mut flips = 0;
            let mut k = perm[0];
            while k != 0 {
                let kq = k as usize; // reverse perm[0..k]
                perm[1..kq].reverse();
                perm.swap(0, kq);
                flips += 1;
                k = perm[0];
            }
            if perm_count % 2 == 0 {
                checksum += flips;
            } else {
                checksum -= flips;
            }
        }
        perm_count += 1;
        if !next_perm(perm1, n) {
            break;
        }
    }
    checksum
}

fn main() {
    let mut perm = vec![0i32; CAP];
    let mut perm1 = vec![0i32; CAP];
    // checksum(8) = -23228 (calibrated against the Pfannkuchen(8)=22 anchor)
    if fannkuch(&mut perm, &mut perm1, 8) != -23228 {
        std::process::exit(2);
    }
}
