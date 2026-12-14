/* c-ref/csv-parser-escape.c — the parser maintenance variant (S4-5):
 * the base parser + escape handling (quoted fields, "" escapes).
 *
 * Build: clang -O2 -o csv-parser-escape.exe csv-parser-escape.c
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define MAX_FIELDS 8
#define MAX_LEN 64

/* parse one row with quoting: "a,b" is one field; "" inside quotes is
 * a literal quote */
static int parse_row(const char *line, char fields[][MAX_LEN]) {
    int n = 0;
    const char *p = line;
    while (*p && n < MAX_FIELDS) {
        char *out = fields[n];
        int o = 0;
        if (*p == '"') {
            p++;
            for (;;) {
                if (!*p) break;
                if (*p == '"') {
                    if (p[1] == '"') {  /* "" escape: one literal quote */
                        if (o < MAX_LEN - 1) out[o++] = '"';
                        p += 2;
                        continue;
                    }
                    break;  /* the closing quote */
                }
                if (o < MAX_LEN - 1) out[o++] = *p;
                p++;
            }
            if (*p == '"') p++;  /* consume the closing quote */
        } else {
            while (*p && *p != ',' && *p != '\n') {
                if (o < MAX_LEN - 1) out[o++] = *p;
                p++;
            }
        }
        out[o] = 0;
        n++;
        if (*p == ',') p++;
    }
    return n;
}

int main(void) {
    char fields[MAX_FIELDS][MAX_LEN];
    /* a quoted field containing a comma: one field */
    int n = parse_row("\"a,b\",c", fields);
    if (n != 2 || strcmp(fields[0], "a,b") || strcmp(fields[1], "c"))
        return 2;
    /* "" escape: a literal quote inside a quoted field */
    n = parse_row("\"say \"\"hi\"\"\",x", fields);
    if (n != 2 || strcmp(fields[0], "say \"hi\"") || strcmp(fields[1], "x"))
        return 3;
    return 0;
}
