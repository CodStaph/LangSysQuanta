/* c-ref/slab.c — slab 分配器试金石的 C 参照实现（GS1 D-GS1-3）。
 *
 * 对照档案：dossiers/slab/accept.ls（SD9 试金石——侵入式空闲链
 * slab：build_free_list / ptr_read / ptr_write 三原语）。
 * 本参照与 L-Sys 档案及 rust-ref/slab.rs **逻辑等价**（人审对照），
 * 不设机器等价断言。
 *
 * unsafe 审计锚点对应：三个原语在 C 侧就是普通指针读写（ intrusive
 * free list 的本质）——与 L-Sys 的审计原语一一对应。
 *
 * 构建：clang -O2 -o slab.exe slab.c
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define OBJ      64
#define MAX_BYTES 4096

typedef struct Free {
    struct Free *next;
} Free;

typedef struct {
    uint8_t *base;
    size_t   cap;
    Free    *free;
    size_t   used;
} Slab;

/* 审计原语 1：build_free_list —— 原始内存上建侵入式空闲链 */
static Free *build_free_list(uint8_t *mem, size_t cap) {
    Free *head = NULL;
    size_t off = cap;
    while (off >= OBJ) {
        off -= OBJ;
        Free *slot = (Free *)(mem + off);
        slot->next = head;          /* deref-write */
        head = slot;
    }
    return head;
}

static int slab_new(Slab *s, uint8_t *mem, size_t cap) {
    if (cap % OBJ != 0 || cap > MAX_BYTES) return 0;
    s->base = mem;
    s->cap  = cap;
    s->free = build_free_list(mem, cap);
    s->used = 0;
    return 1;
}

/* 审计原语 2：ptr_read —— alloc 弹出链头并读其 next */
static uint8_t *slab_alloc(Slab *s) {
    Free *head = s->free;
    if (head == NULL) return NULL;
    s->free = head->next;           /* deref-read */
    s->used += 1;
    return (uint8_t *)head;
}

/* 审计原语 3：ptr_write —— free 压回链头并写其 next */
static void slab_free(Slab *s, uint8_t *p) {
    if (p == NULL) return;
    Free *f = (Free *)p;
    f->next = s->free;              /* deref-write */
    s->free = f;
    s->used -= 1;
}

int main(void) {
    /* 等量工作（与 L-Sys accept.ls 的分配/释放循环同规模）：
       4096 字节 slab，alloc/free 各 1000 次 */
    uint8_t *mem = malloc(MAX_BYTES);
    Slab s;
    if (!slab_new(&s, mem, MAX_BYTES)) return 2;
    for (int i = 0; i < 1000; i++) {
        uint8_t *p = slab_alloc(&s);
        if (p == NULL) return 3;
        p[0] = (uint8_t)i;
        slab_free(&s, p);
    }
    /* 满载面：alloc 到耗尽 */
    int n = 0;
    uint8_t *ptrs[MAX_BYTES / OBJ];
    for (int i = 0; i < MAX_BYTES / OBJ; i++) {
        ptrs[i] = slab_alloc(&s);
        if (ptrs[i] == NULL) break;
        n++;
    }
    if (n != MAX_BYTES / OBJ) return 4;
    for (int i = 0; i < n; i++) slab_free(&s, ptrs[i]);
    if (s.used != 0) return 5;
    free(mem);
    return 0;
}
