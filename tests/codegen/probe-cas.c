// scratch probe (S2-3 debugging): trace the CAS-loop cell step by step.
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

typedef struct { volatile int64_t v; } atomic_cell;
typedef void (*irq_fn)(atomic_cell*);
static irq_fn irq_vector[8] = {0};
void ls_exit(int code);
void _start(void);
int64_t main(void);
void raise_irq(uint32_t level, atomic_cell* cell);
static void irq_regs_init(void);

static void outb_p(uint16_t port, uint8_t v) {
    __asm__ volatile("mov %0, %%dx; outb %%al, %%dx" : : "r"(port), "a"(v) : "dx");
}
static void dbg16(const char* tag, uint16_t v) {
    unsigned i; const unsigned char* p = (const unsigned char*)tag;
    for (i = 0; i < 4; i++) outb_p(0x3f8, *p++);
    p = (const unsigned char*)&v;
    for (i = 0; i < 2; i++) outb_p(0x3f8, *p++);
}
static void dbg64(const char* tag, uint64_t v) {
    unsigned i; const unsigned char* p = (const unsigned char*)tag;
    for (i = 0; i < 4; i++) outb_p(0x3f8, *p++);
    p = (const unsigned char*)&v;
    for (i = 0; i < 8; i++) outb_p(0x3f8, *p++);
}

void ls_exit(int code) {
    outb_p(0x3f8, (uint8_t)code);
    __asm__ volatile("mov $0x604, %%dx; mov $0x2000, %%eax; outw %%ax, %%dx" : : : "eax", "dx");
    __builtin_unreachable();
}
static void ls_free(void* p) { (void)p; }
void ls_panic(const char* m) { (void)m; ls_exit(0xaa); }

static int64_t atomic_load_int64_t(volatile int64_t* p) { return __atomic_load_n(p, __ATOMIC_SEQ_CST); }
static int64_t atomic_fetch_add_int64_t(volatile int64_t* p, int64_t d) { return __atomic_fetch_add(p, d, __ATOMIC_SEQ_CST); }

void raise_irq(uint32_t level, atomic_cell* cell) {
    if (level < 8 && irq_vector[level]) { irq_vector[level](cell); }
}
void _start(void) { irq_regs_init(); ls_exit((int)main()); }

void irq_isr_1(atomic_cell* c) {
    (void)atomic_fetch_add_int64_t(&c->v, 1);
}

int64_t main(void) {
    atomic_cell* c = (&(atomic_cell){.v = 0});
    dbg64("C0", (uint64_t)c->v);
    (void)raise_irq(1, c);
    dbg64("C1", (uint64_t)c->v);
    (void)raise_irq(1, c);
    dbg64("C2", (uint64_t)c->v);
    int64_t v = atomic_load_int64_t(&c->v);
    dbg64("L ", (uint64_t)v);
    return v;
}

static void irq_register(uint32_t level, irq_fn fn) { irq_vector[level] = fn; }
static void irq_regs_init(void) { irq_register(1, irq_isr_1); }
