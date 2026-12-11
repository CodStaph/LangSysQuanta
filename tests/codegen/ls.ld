/* tests/codegen/ls.ld - S2-2: the no_std link script template (x86_64).
 *
 * The freestanding face links user + runtime code into one image at a
 * fixed base (0x400000 - the Linux kernel-boot convention). ENTRY is
 * _start (the runtime skeleton's entry glue -> main -> ls_exit).
 * Sections: .text/.rodata/.data/.bss; the .bss zero-fill is the
 * allocator's heap (ls_heap) + any zeroed data.
 *
 * Usage: clang -target x86_64-unknown-linux-gnu -ffreestanding -nostdlib
 *        -T tests/codegen/ls.ld -o image tests/codegen/counter.c
 * (QEMU: qemu-system-x86_64 -kernel image -display none)
 */

ENTRY(_start)

SECTIONS
{
    . = 0x400000;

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
        *(.comment)
        *(.eh_frame)
    }
}
