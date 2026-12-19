/* direct/simple-driver.c — LLM-direct: MMIO driver without L-Sys */
#include <stdint.h>
#include <stdatomic.h>
struct Cell { _Atomic int64_t v; };
int main(void) {
    struct Cell c; atomic_store(&c.v, 0);
    atomic_store(&c.v, 3);
    if (atomic_load(&c.v) != 3) return 2;
    return 3;
}
