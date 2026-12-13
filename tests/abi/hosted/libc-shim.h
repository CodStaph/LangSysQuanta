/* tests/abi/hosted/libc-shim.h - the hosted POSIX subset shim (S4-2,
 * decision 1: file/mmap/time primitives - the benchmark minimal set;
 * threads lives in the hosted runtime skeleton's externs, its L-Sys
 * bridge is the S4-9 true-concurrency face). The L-Sys mirror is
 * bindgen-generated (S4-1 face): hosted programs declare these externs
 * and link libc at run time. */
int  file_open(const unsigned char *path, int flags);
int  file_read(int fd, unsigned char *buf, unsigned long count);
int  file_write(int fd, const unsigned char *buf, unsigned long count);
int  file_close(int fd);
unsigned char *map_alloc(unsigned long len, unsigned long hint, int prot);
int  map_free(unsigned char *addr, unsigned long len);
long long clock_now_ms(void);
