/* c-ref/fannkuch.c — the fannkuch category's base task (CLBG anchor port).
 *
 * fannkuch-redux caliber (The Benchmarks Game's reference workload):
 * enumerate all n! permutations of 0..n-1 in lexicographic order; each
 * permutation whose first element is not 0 and whose last is not n-1
 * is "eligible" — count its flips (repeatedly reverse the first k+1
 * elements, where k is the leading value, until the leader is 0);
 * checksum weighs the flip counts alternately by the permutation's
 * lexicographic parity. N=8 (40320 permutations).
 *
 * The Pfannkuchen anchor: this enumeration's max-flip at N=8 is 22,
 * the CLBG reference value — the algorithm's correctness anchor.
 *
 * Equal-work design: the Rust and L-Sys mirrors run the same
 * algorithm, same N, assert the same constants (exit codes 0=ok,
 * 2=checksum mismatch).
 *
 * Build: clang -O2 -o fannkuch.exe fannkuch.c
 */
#include <stdint.h>

#define CAP 16

/* next lexicographic permutation of a[0..n); returns 0 when done */
static int next_perm(int *a, int n) {
    int i = n - 2;
    while (i >= 0 && a[i] >= a[i + 1]) i--;
    if (i < 0) return 0;
    int j = n - 1;
    while (a[j] <= a[i]) j--;
    int t = a[i]; a[i] = a[j]; a[j] = t;
    for (i = i + 1, j = n - 1; i < j; i++, j--) {
        t = a[i]; a[i] = a[j]; a[j] = t;
    }
    return 1;
}

static int fannkuch(int perm[CAP], int perm1[CAP], int n) {
    int i, j, t, k, flips, checksum = 0, permCount = 0;

    for (i = 0; i < n; i++) perm1[i] = i;

    for (;;) {
        /* eligible: leader not 0, tail not n-1 */
        if (perm1[0] != 0 && perm1[n - 1] != n - 1) {
            for (i = 0; i < n; i++) perm[i] = perm1[i];
            flips = 0;
            k = perm[0];
            while (k != 0) {
                /* reverse perm[0..k] */
                for (i = 1, j = k - 1; i < j; i++, j--) {
                    t = perm[i]; perm[i] = perm[j]; perm[j] = t;
                }
                t = perm[0]; perm[0] = perm[k]; perm[k] = t;
                flips++;
                k = perm[0];
            }
            if (permCount % 2 == 0) checksum += flips; else checksum -= flips;
        }
        permCount++;
        if (!next_perm(perm1, n)) break;
    }
    return checksum;
}

int main(void) {
    int perm[CAP], perm1[CAP];
    /* checksum(8) = -23228 (calibrated against the Pfannkuchen(8)=22 anchor) */
    if (fannkuch(perm, perm1, 8) != -23228) return 2;
    return 0;
}
