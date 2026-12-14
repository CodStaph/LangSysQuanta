/* classify.c - maintenance variant: add the n==2 case (400). */
#include <stdio.h>
#include <stdlib.h>
int classify(int n) { return n == 0 ? 100 : n == 1 ? 300 : n == 2 ? 400 : 200; }
int main(void) {
    if (classify(0) != 100) return 1;
    if (classify(1) != 300) return 2;
    if (classify(2) != 400) return 4;
    if (classify(9) != 200) return 3;
    return 0;
}
