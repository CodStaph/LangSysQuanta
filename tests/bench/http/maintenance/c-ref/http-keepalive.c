/* c-ref/http-keepalive.c — the http maintenance variant (S4-5): the
 * base server + keep-alive support (HTTP/1.1 Connection: keep-alive).
 *
 * Build: clang -O2 -o http-keepalive.exe http-keepalive.c
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define BUF 512

/* the connection policy: HTTP/1.1 defaults keep-alive; 1.0 needs the
 * explicit header */
static int wants_keepalive(const char *req) {
    const char *p = strstr(req, "Connection:");
    if (p) {
        p += 11;
        while (*p == ' ') p++;
        if (strncmp(p, "keep-alive", 10) == 0) return 1;
        if (strncmp(p, "close", 5) == 0) return 0;
    }
    return strncmp(req, "GET ", 4) == 0
        && strstr(req, "HTTP/1.1") != NULL;
}

int main(void) {
    const char *v11 =
        "GET /health HTTP/1.1\r\nHost: local\r\n\r\n";
    const char *v10_close =
        "GET /health HTTP/1.0\r\nConnection: close\r\n\r\n";
    if (!wants_keepalive(v11)) return 2;
    if (wants_keepalive(v10_close)) return 3;
    /* the reply carries the policy */
    const char *body = "OK";
    printf("HTTP/1.1 200 OK\r\nConnection: keep-alive\r\n"
           "Content-Length: %zu\r\n\r\n%s",
           strlen(body), body);
    return 0;
}
