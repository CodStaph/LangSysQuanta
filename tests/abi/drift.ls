// tests/abi/drift.ls - drifted L-Sys struct (abi-check negative).
#[repr(C)]
struct DriftReg {
    control: U32,
    status: U8,
    divisor: U16,
}
