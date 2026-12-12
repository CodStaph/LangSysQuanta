/* tests/codegen/ls-qemu.ld - S2-3 fix: the QEMU-bootable link script.
 *
 * The kernel face image for tools/qemu-run: the multiboot1 header
 * (mb_entry.S, .mb section rides first - QEMU scans the file's first
 * 8 KiB for the magic) + the codegen'd C compiled for i386 (the
 * multiboot1 path enters in 32-bit protected mode). ENTRY is _start
 * (the runtime skeleton's entry glue -> main -> ls_exit).
 *
 * Usage: clang -target i386-unknown-linux-gnu -ffreestanding -nostdlib
 *        -no-pie -T tests/codegen/ls-qemu.ld -o kernel-qemu.elf
 *        kernel-qemu.c mb_entry.o
 * (QEMU: qemu-system-x86_64 -kernel kernel-qemu.elf -display none
 *  -device isa-debug-exit)
 */

ENTRY(mb_entry)

SECTIONS
{
    . = 0x400000;

    .mb : {
        *(.mb)
    }

    .text : {
        *(.text)
        *(.text.*)
    }

    .rodata : {
        *(.rodata)
        *(.rodata.*)
    }

    .data : {
        *(.data)
        *(.data.*)
    }

    .bss : {
        *(.bss)
        *(.bss.*)
        *(COMMON)
    }

    /DISCARD/ : {
        *(.note)
        *(.note.*)
        *(.comment)
        *(.eh_frame)
    }
}
