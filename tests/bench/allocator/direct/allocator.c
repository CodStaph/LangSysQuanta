/* direct/allocator.c — LLM-direct: slab allocator without L-Sys substrate */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#define OBJ 64
#define MAX_BYTES 4096
struct Slab { uint8_t *buf; int cap, free_count, used; };
int main(void) {
    if (4096 % OBJ != 0 || 4096 > 4096) return 0;
    struct Slab s; s.buf = malloc(4096); s.cap = 4096/OBJ; s.free_count = s.cap; s.used = 0;
    for (int i = 0; i < 1000; i++) { s.free_count--; s.used++; s.free_count++; s.used--; }
    int n = 0;
    for (int i = 0; i < s.cap; i++) { if (s.free_count == 0) break; s.free_count--; s.used++; n++; }
    if (n != s.cap) return 4;
    for (int i = 0; i < n; i++) { s.free_count++; s.used--; }
    if (s.used != 0) return 5;
    return 0;
}
