/* c-ref/fannkuch-maxflip.c — the fannkuch maintenance variant (CLBG
 * anchor port): base enumeration + max-flip tracking (the Pfannkuchen
 * segment of fannkuch-redux — the maximum flip count over all
 * eligible permutations, and the lexicographic position where it is
 * first reached).
 *
 * Equal work to rust-ref/fannkuch-maxflip.rs and
 * ls-ref/fannkuch-maxflip.ls: same algorithm, same N, same assertions.
 *
 * Build: clang -O2 -o fannkuch-maxflip.exe fannkuch-maxflip.c
 * Exit codes: 0=ok, 2=checksum mismatch, 3=maxflips mismatch,
 * 4=max position mismatch.
 */
#include <stdint.h>

#define CAP 16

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

/* the maintenance face: out[0] = maxflips, out[1] = its first position */
static int fannkuch(int perm[CAP], int perm1[CAP], int out[2], int n) {
    int i, j, t, k, flips;
    int checksum = 0, permCount = 0, maxflips = 0, maxAt = -1;

    for (i = 0; i < n; i++) perm1[i] = i;

    for (;;) {
        if (perm1[0] != 0 && perm1[n - 1] != n - 1) {
            for (i = 0; i < n; i++) perm[i] = perm1[i];
            flips = 0;
            k = perm[0];
            while (k != 0) {
                for (i = 1, j = k - 1; i < j; i++, j--) {
                    t = perm[i]; perm[i] = perm[j]; perm[j] = t;
                }
                t = perm[0]; perm[0] = perm[k]; perm[k] = t;
                flips++;
                k = perm[0];
            }
            if (permCount % 2 == 0) checksum += flips; else checksum -= flips;
            /* the maintenance feature: max-flip tracking */
            if (flips > maxflips) { maxflips = flips; maxAt = permCount; }
        }
        permCount++;
        if (!next_perm(perm1, n)) break;
    }
    out[0] = maxflips;
    out[1] = maxAt;
    return checksum;
}

int main(void) {
    int perm[CAP], perm1[CAP], out[2];
    int checksum = fannkuch(perm, perm1, out, 8);
    if (checksum != -23228) return 2;
    /* maxflips(8) = Pfannkuchen(8) = 22 — the CLBG reference value */
    if (out[0] != 22) return 3;
    /* first reached at lexicographic position 25652 */
    if (out[1] != 25652) return 4;
    return 0;
}
