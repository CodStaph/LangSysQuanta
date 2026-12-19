/* direct/lock-free-queue.c — LLM-direct: SPSC queue without L-Sys substrate */
#include <stdint.h>
#include <stdatomic.h>
struct Q { _Atomic int64_t buf[4]; _Atomic int64_t head, tail; };
int main(void) {
    struct Q q; atomic_store(&q.head, 0); atomic_store(&q.tail, 0);
    for (int i = 0; i < 100; i++) {
        atomic_store(&q.buf[atomic_load(&q.tail) % 4], i);
        atomic_store(&q.tail, atomic_load(&q.tail) + 1);
        if (atomic_load(&q.buf[atomic_load(&q.head) % 4]) != i) return 2;
        atomic_store(&q.head, atomic_load(&q.head) + 1);
    }
    return 0;
}
