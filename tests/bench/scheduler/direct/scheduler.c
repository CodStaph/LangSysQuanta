/* direct/scheduler.c — LLM-direct: round-robin scheduler without L-Sys */
#include <stdint.h>
int main(void) {
    int head = 0, tail = 3, t1 = 3, t2 = 3, t3 = 3, done = 0;
    while (done < 9) {
        if (head == tail) return 2;
        int id = head % 3;
        head++;
        if (id == 0) { t1--; done++; if (t1 > 0) tail++; }
        else if (id == 1) { t2--; done++; if (t2 > 0) tail++; }
        else { t3--; done++; if (t3 > 0) tail++; }
    }
    if (done != 9) return 3;
    return 9;
}
