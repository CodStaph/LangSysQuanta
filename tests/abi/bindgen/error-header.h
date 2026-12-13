/* tests/abi/bindgen/error-header.h - bindgen corpus (S4-1): the error
 * domain face - typedef enum with explicit values, a struct carrying an
 * enum field, prototypes taking/returning the enum (baremetal.md
 * section 1 rule 4: enum crosses FFI as repr(C) + explicit integer
 * repr; L-Sys variants are sequential, matching C implicit values). */
#include <stdint.h>

typedef enum ErrorCode {
    ERR_OK = 0,
    ERR_BUSY = 1,
    ERR_FAULT = 2,
    ERR_TIMEOUT = 3
} ErrorCode;

typedef struct {
    ErrorCode code;
    uint32_t  detail;
} ErrorRecord;

ErrorCode error_init(ErrorRecord *rec);
ErrorCode error_update(ErrorRecord *rec, uint32_t detail);
uint32_t error_detail(const ErrorRecord *rec);
