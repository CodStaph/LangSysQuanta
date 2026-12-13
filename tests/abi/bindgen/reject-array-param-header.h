/* tests/abi/bindgen/reject-array-param-header.h - bindgen negative
 * corpus (S4-1): array parameters are the deferred face (decision 8) -
 * ls-bindgen must fail loudly, not silently drop the array. */
#include <stdint.h>

void crc32(const uint8_t *data, size_t len);
int  parse(const uint8_t buf[64]);
