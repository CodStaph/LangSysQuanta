/* classify-direct.c - the LLM-direct arm: written directly in C
 * (no language substrate) - the same task, self-testing main. */
#include <stdio.h>
#include <stdlib.h>
int classify(int n) { return n == 0 ? 100 : n == 1 ? 300 : 200; }
int main(void) {
    if (classify(0) != 100) return 1;
    if (classify(1) != 300) return 2;
    if (classify(9) != 200) return 3;
    return 0;
}
