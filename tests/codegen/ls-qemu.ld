/* tests/codegen/ls-qemu.ld - S2-3 fix: the QEMU-bootable link script.
 *
 * The kernel face image for tools/qemu-run: the multiboot1 header
 * (mb_entry.S, .mb section rides first - QEMU scans the file's first
 * 8 KiB for the magic) + the codegen'd C compiled for i386 (the
 * multiboot1 path enters in 32-bit protected mode). ENTRY is mb_entry
 * (the multiboot entry wrapper: IOPL + CR4 SSE enable -> _start).
 *
 * The data + bss sections ride INSIDE the .text output section: the
 * SeaBIOS/QEMU multiboot ELF path loads file-backed PT_LOADs; a
 * separate .data/.bss segment breaks it (diagnosed 2026-12-13: a
 * third LOAD segment or a filesz=0 .bss segment leaves the data
 * unmapped -> #PF -> triple fault; merging into .text keeps two
 * file-backed LOADs). A writable tail inside an RX segment is fine
 * for a freestanding kernel (no W^X enforcement on this path).
 *
 * Usage: clang -target i386-unknown-linux-gnu -ffreestanding -nostdlib
 *        -no-pie -fno-pic -fno-zero-initialized-in-bss -T ls-qemu.ld
 *        -o kernel-qemu.elf kernel-qemu.c mb_entry.o
 * (QEMU: qemu-system-x86_64 -kernel kernel-qemu.elf -display none)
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
        *(.data)
        *(.data.*)
        *(.rodata)
        *(.rodata.*)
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
