/* tests/abi/bindgen/slab-header.h - bindgen corpus (S4-1): the slab
 * stone's C header face - struct with nested pointer field, scalar
 * pointers, and function prototypes (the shapes tests/gs1/c-ref/slab.c
 * needs). */
#include <stdint.h>
#include <stddef.h>

typedef struct Free {
    struct Free *next;
} Free;

typedef struct {
    uint8_t *base;
    size_t   cap;
    Free    *free;
    size_t   used;
} Slab;

/* prototypes: scalars + pointers (decision 8 subset) */
int  slab_init(Slab *s, uint8_t *base, size_t cap);
uint8_t *slab_alloc(Slab *s, uint32_t obj_size);
void slab_free(Slab *s, uint8_t *obj);
uint32_t slab_count(const Slab *s);
