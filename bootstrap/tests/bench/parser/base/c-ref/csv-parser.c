/* c-ref/csv-parser.c — the parser category's base task (S4-5).
 *
 * A CSV row parser: fixed-width fields, no quoting (the base face);
 * the maintenance variant adds escape handling. The L-Sys task is
 * the same parser in the safe subset (the four-arm evaluation's
 * parser category - decision 2's six first).
 *
 * Build: clang -O2 -o csv-parser.exe csv-parser.c
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define MAX_FIELDS 8
#define MAX_LEN 64

/* parse one row (no quotes): fields split on commas */
static int parse_row(const char *line, char fields[][MAX_LEN]) {
    int n = 0;
    const char *p = line;
    while (*p && n < MAX_FIELDS) {
        const char *start = p;
        while (*p && *p != ',' && *p != '\n') p++;
        size_t len = (size_t)(p - start);
        if (len >= MAX_LEN) len = MAX_LEN - 1;
        memcpy(fields[n], start, len);
        fields[n][len] = 0;
        n++;
        if (*p == ',') p++;
    }
    return n;
}

int main(void) {
    char fields[MAX_FIELDS][MAX_LEN];
    int n = parse_row("alpha,beta,gamma,delta", fields);
    if (n != 4) return 2;
    if (strcmp(fields[0], "alpha") || strcmp(fields[1], "beta")
        || strcmp(fields[2], "gamma") || strcmp(fields[3], "delta"))
        return 3;
    /* an empty field parses to an empty string */
    n = parse_row("a,,c", fields);
    if (n != 3 || fields[1][0] != 0) return 4;
    return 0;
}
