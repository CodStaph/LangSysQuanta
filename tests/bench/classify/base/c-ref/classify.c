/* classify.c - classify an int: 0->100, 1->300, else->200 (the task).
 * Self-testing main (the runner passes no argv - the assertions are
 * fixed inputs, matching the L-Sys arm's shape). */
#include <stdio.h>
#include <stdlib.h>
int classify(int n) { return n == 0 ? 100 : n == 1 ? 300 : 200; }
int main(void) {
    if (classify(0) != 100) return 1;
    if (classify(1) != 300) return 2;
    if (classify(9) != 200) return 3;
    return 0;
}
