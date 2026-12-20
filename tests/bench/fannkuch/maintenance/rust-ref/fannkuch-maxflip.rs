//! rust-ref/fannkuch-maxflip.rs — the fannkuch maintenance variant
//! (CLBG anchor port): base enumeration + max-flip tracking (the
//! Pfannkuchen segment of fannkuch-redux — the maximum flip count over
//! all eligible permutations, and the lexicographic position where it
//! is first reached).
//!
//! Equal work to c-ref/fannkuch-maxflip.c and
//! ls-ref/fannkuch-maxflip.ls: same algorithm, same N, same assertions
//! (exit 0=ok, 2=checksum, 3=maxflips, 4=max position).

const CAP: usize = 16;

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

/// the maintenance face: returns (checksum, maxflips, first max position)
fn fannkuch(perm: &mut [i32], perm1: &mut [i32], n: usize) -> (i32, i32, isize) {
    let mut checksum: i32 = 0;
    let mut perm_count: usize = 0;
    let mut maxflips: i32 = 0;
    let mut max_at: isize = -1;

    for i in 0..n {
        perm1[i] = i as i32;
    }

    loop {
        if perm1[0] != 0 && perm1[n - 1] != (n as i32 - 1) {
            perm[..n].copy_from_slice(&perm1[..n]);
            let mut flips = 0;
            let mut k = perm[0];
            while k != 0 {
                let kq = k as usize;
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
            // the maintenance feature: max-flip tracking
            if flips > maxflips {
                maxflips = flips;
                max_at = perm_count as isize;
            }
        }
        perm_count += 1;
        if !next_perm(perm1, n) {
            break;
        }
    }
    (checksum, maxflips, max_at)
}

fn main() {
    let mut perm = vec![0i32; CAP];
    let mut perm1 = vec![0i32; CAP];
    let (checksum, maxflips, max_at) = fannkuch(&mut perm, &mut perm1, 8);
    if checksum != -23228 {
        std::process::exit(2);
    }
    // maxflips(8) = Pfannkuchen(8) = 22 — the CLBG reference value
    if maxflips != 22 {
        std::process::exit(3);
    }
    // first reached at lexicographic position 25652
    if max_at != 25652 {
        std::process::exit(4);
    }
}
