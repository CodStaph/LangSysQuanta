/* tests/fuzz/csv-fuzz.c — S4-9: the libFuzzer harness for the parser
 * category's base mirror (csv-parser.c's parse_row, fuzz copy).
 *
 * The contract: LLVMFuzzerTestOneInput(data, size) parses the buffer as a
 * CSV row - the harness must never crash (memory safety of the parser
 * face under random input). The parse logic mirrors csv-parser.c's
 * parse_row (fixed-width fields, no quoting - the base face).
 *
 * Build (Linux CI): clang -fsanitize=fuzzer,faddress -o csv-fuzz
 *   csv-fuzz.c tests/fuzz/csv-fuzz.c  (the mirror + the harness)
 * Build (syntax gate): clang -fsyntax-only csv-fuzz.c
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define MAX_FIELDS 8
#define MAX_LEN 64

/* the fuzz copy of parse_row (mirrors csv-parser.c) */
static int parse_row(const uint8_t *data, size_t size,
                    char out[][MAX_LEN], int max_fields) {
    int fields = 0;
    size_t i = 0;
    while (i < size && fields < max_fields) {
        size_t o = 0;
        while (i < size && data[i] != ',') {
            if (o < MAX_LEN - 1) out[fields][o++] = (char)data[i];
            i++;
        }
        out[fields][o] = 0;
        fields++;
        if (i < size && data[i] == ',') i++;
    }
    return fields;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    char fields[MAX_FIELDS][MAX_LEN];
    int n = parse_row(data, size, fields, MAX_FIELDS);
    /* the contract: no crash (the parse bounds hold); the field count
     * is within the mirror's limits */
    if (n < 0 || n > MAX_FIELDS) return 1;
    for (int i = 0; i < n; i++) {
        if (strlen(fields[i]) >= MAX_LEN) return 1;
    }
    return 0;
}
