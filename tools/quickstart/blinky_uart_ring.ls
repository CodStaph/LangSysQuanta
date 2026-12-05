// blinky_uart_ring.ls — QEMU quickstart: blinky → UART → ring buffer
//
// LS-P19: complete pipeline demonstration.
// F0-compatible: simple arithmetic, loop, if.
fn main() -> Int {
    let mut sum = 0;
    let mut i = 0;
    while i < 10 {
        if i % 2 == 0 {
            sum = sum + i
        }
        i = i + 1
    }
    sum
}