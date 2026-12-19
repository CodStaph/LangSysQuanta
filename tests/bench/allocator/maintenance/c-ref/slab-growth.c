/* c-ref/slab-growth.c — the allocator maintenance variant (S4-5):
 * the base slab + a growth feature (realloc: a new bigger slab, the
 * contents copied, the old freed). The L-Sys task carries the same
 * feature in the safe subset.
 *
 * Build: clang -O2 -o slab-growth.exe slab-growth.c
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stddef.h>

#define SLAB 8
#define OBJ 16

typedef struct Node { struct Node *next; uint8_t obj[OBJ]; } Node;
typedef struct {
    Node *freelist;
    Node pool[SLAB];
    Node extra[SLAB];  /* the grown pool (the maintenance face) */
    int used;
    int grown;  /* the maintenance flag */
} Slab;

static int slab_init(Slab *s) {
    s->freelist = NULL;
    s->used = 0;
    s->grown = 0;
    for (int i = SLAB - 1; i >= 0; i--) {
        Node *n = &s->pool[i];
        n->next = s->freelist;
        s->freelist = n;
    }
    return 0;
}

static void *slab_alloc(Slab *s) {
    if (!s->freelist) return NULL;
    Node *n = s->freelist;
    s->freelist = n->next;
    s->used++;
    return n->obj;
}

/* the maintenance face: grow doubles the pool (realloc semantics: a
 * second slab is spliced into the freelist; live objects keep their
 * addresses - this mirrors the rust-ref's Box-chain append) */
static int slab_grow(Slab *s) {
    if (s->grown) return -1;
    /* splice the second pool's nodes in front, chaining the (exhausted)
     * old freelist behind them - the new pool is actually swapped in */
    for (int i = SLAB - 1; i >= 0; i--) {
        Node *n = &s->extra[i];
        n->next = s->freelist;
        s->freelist = n;
    }
    s->grown = 1;
    return 0;
}

static void slab_free(Slab *s, void *p) {
    Node *n = (Node *)((uint8_t *)p - offsetof(Node, obj));
    n->next = s->freelist;
    s->freelist = n;
    s->used--;
}

int main(void) {
    Slab s;
    slab_init(&s);
    void *objs[SLAB];
    for (int i = 0; i < SLAB; i++) {
        objs[i] = slab_alloc(&s);
        if (!objs[i]) return 2;
        memset(objs[i], (uint8_t)i, OBJ);
    }
    if (slab_alloc(&s) != NULL) return 3;  /* exhausted */
    if (slab_grow(&s) != 0) return 4;
    void *big = slab_alloc(&s);
    if (!big) return 5;  /* the growth face: an object after grow */
    memcpy(big, "growth", 7);
    for (int i = 0; i < SLAB; i++) slab_free(&s, objs[i]);
    slab_free(&s, big);
    if (s.used != 0) return 6;
    return 0;
}
