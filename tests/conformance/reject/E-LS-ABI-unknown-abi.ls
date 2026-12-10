// EXPECT: E-LS-ABI
// Negative: unknown ABI string at the extern declaration — the known-ABI
// set on the pilot surface is {"C", "host"} (SD3, 08 §1 P-A; the checker
// rejects statically rather than silently mis-binding a foreign call).
extern "win64_fastcall" fn host_add(a: Int, b: Int) -> Int;

fn main() -> Int {
    0
}
