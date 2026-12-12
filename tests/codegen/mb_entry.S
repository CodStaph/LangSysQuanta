; tests/codegen/mb_entry.S - S2-3 fix: the multiboot1 header + the
; i386 atomic shims for the QEMU kernel face.
;
; QEMU's -kernel multiboot1 path (load_multiboot, the ELF32 branch)
; loads this image; SeaBIOS's fw_cfg boot (multiboot_dma.bin) jumps to
; the entry in 32-bit protected mode with I/O denied by the TSS
; bitmap - the entry wrapper (mb_entry) raises IOPL (CPL 0 can write
; it) then jumps to _start.
;
; The generated C uses 64-bit atomic intrinsics which clang lowers to
; library calls on i386 - the shims implement them with lock
; cmpxchg8b. cmpxchg8b requires an 8-byte-ALIGNED operand while the
; i386 ABI only 4-aligns int64_t, so the exchange runs against an
; aligned stack scratch and the result is copied back.
; 64-bit values cross the i386 ABI split (low in the even register,
; high in the odd one); a 64-bit return is EDX:EAX.
;
; Assemble: nasm -f elf32 -o mb_entry.o mb_entry.S
; Link:     clang -target i386-unknown-linux-gnu -ffreestanding -nostdlib
;           -no-pie -T tests/codegen/ls-qemu.ld -o kernel-qemu.elf
;           kernel-qemu.c mb_entry.o
; Run:      qemu-system-x86_64 -kernel kernel-qemu.elf -display none

BITS 32

section .mb align=4
    dd 0x1BADB002          ; multiboot1 magic
    dd 0x00000001          ; flags: load all image segments
    dd -(0x1BADB002 + 0x00000001) ; checksum (magic + flags + checksum == 0)
    dd 0x400000            ; header_addr
    dd 0x400000            ; load_addr
    dd 0                   ; load_end_addr (0 = the whole image)
    dd 0                   ; bss_end_addr

section .text

; the multiboot entry wrapper: multiboot_dma's TSS I/O bitmap denies
; I/O - raise IOPL (we run at CPL 0) then jump to _start
global mb_entry
extern _start
mb_entry:
    pushfd
    pop eax
    or eax, 0x3000          ; IOPL = 3
    push eax
    popfd
    jmp _start

; int64_t __atomic_fetch_add_8(int64_t *p, int64_t v, int memorder)
; args (i386): p=[ebp+8], v_low=[ebp+12], v_high=[ebp+16]
global __atomic_fetch_add_8
__atomic_fetch_add_8:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    sub esp, 8
    and esp, 0fffffff8h      ; the aligned scratch
    mov ebx, [ebp + 8]       ; p
    mov esi, [ebp + 12]      ; v low
    mov edi, [ebp + 16]      ; v high
    mov eax, [ebx]           ; current low
    mov edx, [ebx + 4]       ; current high
    mov [esp], eax           ; scratch = current
    mov [esp + 4], edx
    mov ecx, eax
    add ecx, esi             ; desired low
    mov edi, [ebp + 16]
    add edi, edx             ; desired high (CF clobbered)
    mov ecx, eax
    add ecx, esi             ; desired low, CF = carry
    adc edi, 0               ; desired high += carry
.Lcmpx:
    lock cmpxchg8b [esp]     ; the aligned scratch
    jnz .Lreload
    mov eax, [esp]
    mov edx, [esp + 4]
    mov [ebx], eax           ; copy the new value back
    mov [ebx + 4], edx
    add esp, 8
    pop edi
    pop esi
    pop ebx
    pop ebp                  ; returns the old value in EDX:EAX
    ret
.Lreload:
    mov eax, [ebx]
    mov edx, [ebx + 4]
    mov [esp], eax
    mov [esp + 4], edx
    jmp .Lcmpx

; int64_t __atomic_fetch_sub_8(int64_t *p, int64_t v, int memorder)
global __atomic_fetch_sub_8
__atomic_fetch_sub_8:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    sub esp, 8
    and esp, 0fffffff8h      ; the aligned scratch
    mov ebx, [ebp + 8]       ; p
    mov esi, [ebp + 12]      ; v low
    mov edi, [ebp + 16]      ; v high
    mov eax, [ebx]
    mov edx, [ebx + 4]
    mov [esp], eax
    mov [esp + 4], edx
    mov ecx, eax
    sub ecx, esi             ; desired low
    mov edi, [ebp + 16]
    sub edi, edx             ; desired high (CF clobbered)
    mov ecx, eax
    sub ecx, esi             ; desired low, CF = borrow
    sbb edi, 0               ; desired high -= borrow
.Lcmpx2:
    lock cmpxchg8b [esp]
    jnz .Lreload2
    mov eax, [esp]
    mov edx, [esp + 4]
    mov [ebx], eax
    mov [ebx + 4], edx
    add esp, 8
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret
.Lreload2:
    mov eax, [ebx]
    mov edx, [ebx + 4]
    mov [esp], eax
    mov [esp + 4], edx
    jmp .Lcmpx2

; int64_t __atomic_load_8(int64_t *p, int memorder)
global __atomic_load_8
__atomic_load_8:
    mov ebx, [esp + 4]       ; p
    mov eax, [ebx]
    mov edx, [ebx + 4]
    ret

; void __atomic_store_8(int64_t *p, int64_t v, int memorder)
; args: p=[esp+4], v_low=[esp+8], v_high=[esp+12]
global __atomic_store_8
__atomic_store_8:
    mov ebx, [esp + 4]       ; p
    mov eax, [esp + 8]       ; v low
    mov edx, [esp + 12]      ; v high
    mov [ebx], eax
    mov [ebx + 4], edx
    ret

; the generic (unsuffixed) symbols clang lowers to on i386
global __atomic_load
__atomic_load:
    jmp __atomic_load_8

global __atomic_store
__atomic_store:
    mov ebx, [esp + 4]       ; p
    mov eax, [esp + 8]       ; v low
    mov edx, [esp + 12]      ; v high
    mov [ebx], eax
    mov [ebx + 4], edx
    ret

global __atomic_fetch_add
__atomic_fetch_add:
    jmp __atomic_fetch_add_8

global __atomic_fetch_sub
__atomic_fetch_sub:
    jmp __atomic_fetch_sub_8

; int __atomic_compare_exchange(int64_t *p, int64_t *expected,
;                              int64_t *desired, int weak, int smo, int smo)
; args: p=[esp+4], expected=[esp+8], desired=[esp+12]
; returns EAX = 1 (exchanged) / 0 (failed; *expected updated)
global __atomic_compare_exchange
__atomic_compare_exchange:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    sub esp, 8
    and esp, 0fffffff8h      ; the aligned scratch
    mov ebx, [ebp + 8]       ; p
    mov esi, [ebp + 12]      ; expected
    mov edi, [ebp + 16]      ; desired
.Lce:
    mov eax, [ebx]
    mov edx, [ebx + 4]
    mov [esp], eax
    mov [esp + 4], edx
    cmp eax, [esi]
    jne .Lce_fail
    cmp edx, [esi + 4]
    jne .Lce_fail
    mov ecx, [edi]           ; desired low
    mov edi, [edi + 4]       ; desired high
    lock cmpxchg8b [esp]
    jnz .Lce_fail            ; mismatch: EDX:EAX reloaded
    mov eax, [esp]
    mov edx, [esp + 4]
    mov [ebx], eax
    mov [ebx + 4], edx
    mov eax, 1
    jmp .Lce_done
.Lce_fail:
    mov [esi], eax
    mov [esi + 4], edx
    xor eax, eax
.Lce_done:
    add esp, 8
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret
