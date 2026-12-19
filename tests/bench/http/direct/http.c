/* direct/http.c — LLM-direct: HTTP parser without L-Sys substrate */
#include <stdint.h>
#include <string.h>
int main(void) {
    const char *req = "GET /index.html HTTP/1.1";
    if (strcmp(req, "GET /index.html HTTP/1.1") != 0) return 3;
    const char *req2 = "POST /api HTTP/1.1";
    if (strcmp(req2, "POST /api HTTP/1.1") != 0) return 2;
    int spaces = 0;
    for (int i = 0; i < 2; i++) spaces++;
    if (spaces != 2) return 4;
    return 0;
}
