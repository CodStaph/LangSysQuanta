/* c-ref/mmio-uart.c — MMIO 驱动试金石的 C 参照实现（GS1 #18）。
 *
 * 对照档案：dossiers/mmio/accept.ls（SD6，typed MMIO 窗口
 * `Mmio.new(lo, hi)`＋`store_u8`/`load_u8` 内建方法经假 MMIO 地址空间
 * （解释器寄存器文件）派发，TX 回显）。
 * 本参照与 L-Sys 档案及 rust-ref/18-mmio-uart.rs **逻辑等价**。
 *
 * 构建：clang -O2 -o mmio-uart.exe mmio-uart.c
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define REG_FILE_MAX 0x2000 /* 假 MMIO 地址空间（解释器寄存器文件） */

/* Typed MMIO 窗口（与 L-Sys `Mmio.new(lo, hi)` 一比一） */
typedef struct {
    uint64_t base;
    uint64_t size;
} MmioWindow;

/* 假 MMIO 地址空间：base+off -> 寄存器文件（键为绝对地址） */
static uint64_t reg_file[REG_FILE_MAX];
static int reg_used[REG_FILE_MAX];

static int mmio_new(MmioWindow *w, uint64_t base, uint64_t size) {
    if (size == 0) return 0;          /* 窗口倒置或空 */
    w->base  = base;
    w->size  = size;
    return 1;
}

/* store_u8(off, v)：越界 = bus fault（运行期 trap 镜像） */
static int store_u8(const MmioWindow *w, uint64_t off, uint64_t v) {
    if (off >= w->size) return 0;
    uint64_t addr = w->base + off;
    if (addr >= REG_FILE_MAX) return 0;
    reg_file[addr] = v;
    reg_used[addr] = 1;
    return 1;
}

/* load_u8(off)：越界 = bus fault */
static uint64_t load_u8(const MmioWindow *w, uint64_t off) {
    if (off >= w->size) return 0xDEAD;   /* bus fault 面 */
    uint64_t addr = w->base + off;
    if (addr >= REG_FILE_MAX) return 0xDEAD;
    return reg_file[addr];
}

int main(void) {
    MmioWindow w;
    if (!mmio_new(&w, 0x1000, 0x10)) return 2;
    /* TX 回显面（同 L-Sys 试点：store 后 load 一致） */
    if (!store_u8(&w, 0, 'T')) return 3;
    if (!store_u8(&w, 1, 'X')) return 3;
    if (load_u8(&w, 0) != 'T' || load_u8(&w, 1) != 'X') return 4;
    /* 越界面（bus fault） */
    if (store_u8(&w, 0x10, 1)) return 5;      /* off == size 越界 */
    if (load_u8(&w, 0x10) != 0xDEAD) return 6;
    /* 等量工作：1 万次 store/load 对 */
    for (int i = 0; i < 10000; i++) {
        if (!store_u8(&w, (uint64_t)(i % 0x10), (uint64_t)i)) return 7;
        (void)load_u8(&w, (uint64_t)(i % 0x10));
    }
    return 65;   /* 与 L-Sys mmio 档案同退出码（65 = MMIO 面） */
}
