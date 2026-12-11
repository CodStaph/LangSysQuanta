/* tests/abi/uart-header.h - C header mirror of the L-Sys MMIO device
 * struct (baremetal.md §2: FFI layout must match field-by-field). */
typedef struct {
    uint32_t cr;
    uint32_t dr;
    uint8_t status;
    uint8_t reserved;
} UartReg;
