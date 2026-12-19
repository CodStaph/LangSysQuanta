/* direct/ring-buffer.c — LLM-direct: ring buffer without L-Sys substrate */
#include <stdint.h>
#include <string.h>
int main(void) {
    int64_t buf[4] = {0};
    int head = 0, tail = 0;
    for (int i = 0; i < 100; i++) {
        buf[tail % 4] = i;
        tail++;
        if (buf[head % 4] != i) return 2;
        head++;
    }
    if (head != 100 || tail != 100) return 2;
    return 0;
}
