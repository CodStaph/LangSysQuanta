/* tests/abi/bindgen/uart-protos.h - bindgen corpus (S4-1): MMIO driver
 * prototypes - scalar + pointer params, void returns, const pointer
 * (const drops in the subset: rawptr either way). */
#include <stdint.h>

int  uart_init(uint8_t *regs, uint32_t base);
void uart_putc(uint8_t *regs, char c);
int  uart_getc(uint8_t *regs);
uint8_t uart_status(uint8_t *regs);
void uart_drain(uint8_t *regs);
