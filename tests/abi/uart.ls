// tests/abi/uart.ls - L-Sys mirror of uart-header.h (repr(C) layout).
#[repr(C)]
struct UartReg {
    cr: U32,
    dr: U32,
    status: U8,
    reserved: U8,
}
