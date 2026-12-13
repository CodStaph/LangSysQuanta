// tests/abi/crossmod.ls - the extern "C" cross-module linking corpus
// (S4-1): a program calling two extern "C" functions - the checker binds
// call sites against the declarations (E-LS-ABI), the codegen emits the
// calls with plain C names (no mangling - baremetal.md section 1 rule 7).
extern "C" fn buffer_get() -> rawptr[U8];
extern "C" fn crc32(data: rawptr[U8], len: USize) -> U32;

fn main() -> Int {
    let d = buffer_get();
    crc32(d, 4)
}
