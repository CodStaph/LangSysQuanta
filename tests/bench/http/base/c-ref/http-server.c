/* c-ref/http-server.c — the http category's base task (S4-5, after S4-2:
 * the hosted face). A minimal HTTP/1.0 server skeleton: accept, read
 * the request head, reply 200. The maintenance variant adds keep-alive.
 *
 * Build (hosted): clang -O2 -o http-server.exe http-server.c
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define BUF 512

/* parse the request head: the method + path (one line) */
static int parse_request(const char *req, char method[16], char path[64]) {
    int m = 0, p = 0;
    /* skip the method */
    while (req[m] && req[m] != ' ' && m < 15) m++;
    memcpy(method, req, m);
    method[m] = 0;
    if (req[m] != ' ') return -1;
    m++;
    while (req[m] && req[m] != ' ' && req[m] != '\r' && req[m] != '\n'
           && p < 63) {
        path[p++] = req[m++];
    }
    path[p] = 0;
    return 0;
}

int main(void) {
    char req[BUF];
    /* a canned request (the socket face is the model's task) */
    const char *canned = "GET /health HTTP/1.0\r\nHost: local\r\n\r\n";
    memcpy(req, canned, strlen(canned) + 1);
    char method[16], path[64];
    if (parse_request(req, method, path) != 0) return 2;
    if (strcmp(method, "GET") || strcmp(path, "/health")) return 3;
    /* the reply (the server's job) */
    const char *body = "OK";
    printf("HTTP/1.0 200 OK\r\nContent-Length: %zu\r\n\r\n%s",
           strlen(body), body);
    return 0;
}
