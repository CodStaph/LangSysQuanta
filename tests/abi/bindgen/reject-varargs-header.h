/* tests/abi/bindgen/reject-varargs-header.h - bindgen negative corpus
 * (S4-1): varargs are out of C ABI v1 (baremetal.md section 1 rule 6) -
 * ls-bindgen must fail loudly. */
#include <stdarg.h>
#include <stdint.h>

int log_printf(const char *fmt, ...);
