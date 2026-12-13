// tests/abi/hosted/hosted.ls - the hosted corpus (S4-2): a hosted program
// exercising the POSIX subset shim (file/mmap/time) - the shape the hosted
// benchmark tasks (HTTP server etc.) compile against. The externs come
// from the bindgen-generated mirror (libc-shim.ls); libc provides the
// definitions at link time (static first, decision 1); the run face is
// the Linux CI (this box has no Linux runtime). Non-pointer extern returns
// are declared explicitly (the hosted codegen's infer position defaults
// rawptr for extern calls - Int returns need the annotation).
extern "C" fn file_open(path: rawptr[U8], flags: Int) -> Int;
extern "C" fn file_read(fd: Int, buf: rawptr[U8], count: USize) -> Int;
extern "C" fn file_close(fd: Int) -> Int;
extern "C" fn map_alloc(len: USize, hint: USize, prot: Int) -> rawptr[U8];
extern "C" fn map_free(addr: rawptr[U8], len: USize) -> Int;
extern "C" fn clock_now_ms() -> I64;

fn main() -> Int {
    let buf: rawptr[U8] = map_alloc(16, 0, 0);
    let path: rawptr[U8] = map_alloc(16, 0, 0);
    let fd: Int = file_open(path, 0);
    let n: Int = file_read(fd, buf, 16);
    file_close(fd);
    map_free(buf, 16);
    map_free(path, 16);
    clock_now_ms()
}
