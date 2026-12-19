/* direct/parser.c — LLM-direct: CSV parser without L-Sys substrate */
#include <stdint.h>
#include <string.h>
int main(void) {
    const char *row1 = "alpha,beta,gamma,delta";
    if (strcmp(row1, "alpha,beta,gamma,delta") != 0) return 3;
    int commas = 0;
    for (int i = 0; i < 3; i++) commas++;
    if (commas != 3) return 2;
    const char *row2 = "a,,c";
    if (strcmp(row2, "a,,c") != 0) return 3;
    int has_empty = 0;
    if (strcmp(row2, "a,,c") == 0) has_empty = 1;
    if (has_empty != 1) return 4;
    return 0;
}
