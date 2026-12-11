/* tests/abi/drift-header.h - deliberately drifted header (abi-check
 * negative corpus): type drift + field order swap vs drift.ls. */
typedef struct {
    uint32_t divisor;
    uint8_t status;
    uint32_t control;
} DriftReg;
