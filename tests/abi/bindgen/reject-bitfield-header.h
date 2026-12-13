/* tests/abi/bindgen/reject-bitfield-header.h - bindgen negative corpus
 * (S4-1): bitfields are out of C ABI v1 (baremetal.md section 1 rule 3) -
 * ls-bindgen must fail loudly, not mis-bind. */
typedef struct {
    uint8_t  enable  : 1;
    uint8_t  running : 1;
    uint16_t count;
} DroneCfg;
