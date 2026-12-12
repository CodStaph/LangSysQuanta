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
; Calling convention (clang i386, verified by disassembly 2026-12-13):
; every shim leads with a size word (8) at [esp+0], so the real
; arguments start at [esp+4]; 64-bit values cross as POINTERS
; (__atomic_load writes *dst, __atomic_store reads *src) because the
; i386 ABI cannot pass them in registers; the shims return 64-bit
; values in EDX:EAX. cmpxchg8b's operand pairs are HIGH:LOW
; (EDX:EAX compares, ECX:EBX writes) - the earlier revision staged
; the desired low into ECX and corrupted the cell (S2-fix 2026-12-13).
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
    dd mb_entry            ; entry_addr (the linker resolves it -
                           ; S2-fix: without this field QEMU read the
                           ; next dword (.text code) as the entry and
                           ; triple-faulted before any guest insn)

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
; the codegen'd C uses SSE (movq xmm, [mem]) - SeaBIOS's multiboot entry
; leaves CR4 without OSFXSR/OSXMMEXCPT -> SSE insn = #UD -> triple fault
; (diagnosed 2026-12-13: the pure-asm probes ran, the C ones faulted).
; Ring 0 can write CR4: enable FXSR + OSXMMEXCPT (bits 9|10 = 0x600).
    mov eax, cr4
    or eax, 0x600
    mov cr4, eax
    jmp _start

; int64_t __atomic_fetch_add_8(int64_t* p, int64_t v, int memorder)
; args (i386 size-leading): p=[ebp+12], v_low=[ebp+16], v_high=[ebp+20]
; The aligned cmpxchg8b scratch lives in a REGISTER (EDI): moving ESP
; after the pushes desyncs the epilogue pops (S2-fix 2026-12-13 - the
; earlier revision's pop ebp loaded 0 and ret jumped to EIP=0).
global __atomic_fetch_add_8
__atomic_fetch_add_8:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    mov edi, esp          ; frame top
    and edi, 0fffffff8h   ; aligned
    sub edi, 8            ; the aligned scratch base
    mov esi, [ebp + 12]   ; p
.Lfaa:
    mov eax, [esi]        ; current low (the eventual return value)
    mov edx, [esi + 4]    ; current high
    mov [edi], eax
    mov [edi + 4], edx
    mov ebx, [ebp + 16]   ; v low
    add ebx, eax          ; desired low (CF = carry)
    mov ecx, [ebp + 20]   ; v high
    adc ecx, edx          ; desired high
    lock cmpxchg8b [edi]  ; new value = ECX:EBX (high:low)
    jnz .Lfaa_reload      ; mismatch: EDX:EAX reloaded from memory
    mov eax, [edi]        ; the new value (scratch)
    mov edx, [edi + 4]
    mov ebx, [ebp + 12]   ; p (reload: EBX held desired-low)
    mov [ebx], eax        ; copy the new value back to *p
    mov [ebx + 4], edx
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret
.Lfaa_reload:
    mov eax, [edi]        ; reload current (EDX:EAX from cmpxchg8b)
    mov edx, [edi + 4]
    jmp .Lfaa

global __atomic_fetch_sub_8
__atomic_fetch_sub_8:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    mov edi, esp          ; frame top
    and edi, 0fffffff8h   ; aligned
    sub edi, 8            ; the aligned scratch base
    mov esi, [ebp + 12]   ; p
.Lfas:
    mov eax, [esi]        ; current low (the eventual return value)
    mov edx, [esi + 4]    ; current high
    mov [edi], eax
    mov [edi + 4], edx
    mov ebx, [ebp + 16]   ; v low
    sub ebx, eax          ; desired low (CF = borrow)
    mov ecx, [ebp + 20]   ; v high
    sbb ecx, edx          ; desired high
    lock cmpxchg8b [edi]  ; new value = ECX:EBX (high:low)
    jnz .Lfas_reload      ; mismatch: EDX:EAX reloaded from memory
    mov eax, [edi]        ; the new value (scratch)
    mov edx, [edi + 4]
    mov ebx, [ebp + 12]   ; p (reload: EBX held desired-low)
    mov [ebx], eax        ; copy the new value back to *p
    mov [ebx + 4], edx
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret
.Lfas_reload:
    mov eax, [edi]        ; reload current (EDX:EAX from cmpxchg8b)
    mov edx, [edi + 4]
    jmp .Lfas

; int __atomic_compare_exchange(int64_t* p, int64_t* expected,
;                              int64_t* desired, int weak, int smo, int fmo)
; args (i386 size-leading): p=[ebp+12], expected=[ebp+16], desired=[ebp+20]
; returns EAX = 1 (exchanged) / 0 (failed; *expected updated)
; cmpxchg8b compares EDX:EAX against the scratch and writes ECX:EBX
; on match - the pairs are HIGH:LOW, so the desired high goes to ECX
; and the desired low to EBX (the instrumented revision staged them
; backwards and corrupted the cell, S2-fix 2026-12-13).
global __atomic_compare_exchange
__atomic_compare_exchange:
    push ebp
    mov ebp, esp
    push ebx
    push esi
    push edi
    mov edi, esp          ; frame top
    and edi, 0fffffff8h   ; aligned
    sub edi, 8            ; the aligned scratch base
.Lce:
    mov ebx, [ebp + 12]   ; p
    mov eax, [ebx]        ; current low
    mov edx, [ebx + 4]    ; current high
    mov [edi], eax
    mov [edi + 4], edx
    mov esi, [ebp + 16]   ; expected
    cmp eax, [esi]
    jne .Lce_fail
    cmp edx, [esi + 4]
    jne .Lce_fail
    mov esi, [ebp + 20]   ; desired ptr (expected is dead by now)
    mov ebx, [esi]        ; desired low
    mov ecx, [esi + 4]    ; desired high
    lock cmpxchg8b [edi]  ; compare EDX:EAX, write ECX:EBX (high:low)
    jnz .Lce_fail         ; mismatch: EDX:EAX reloaded from memory
    mov eax, [edi]        ; the new value (scratch)
    mov edx, [edi + 4]
    mov ebx, [ebp + 12]   ; p (reload: EBX held desired-low)
    mov [ebx], eax        ; copy the new value back to *p
    mov [ebx + 4], edx
    mov eax, 1
    jmp .Lce_done
.Lce_fail:
    mov esi, [ebp + 16]   ; expected (reload: ES I may hold desired ptr)
    mov [esi], eax        ; *expected = current
    mov [esi + 4], edx
    xor eax, eax
.Lce_done:
    pop edi
    pop esi
    pop ebx
    pop ebp
    ret

global __atomic_load_8
__atomic_load_8:
    push ebp
    mov ebp, esp
    push ebx
    mov esi, [ebp + 12]   ; src
    mov eax, [esi]
    mov edx, [esi + 4]
    mov ebx, [ebp + 16]   ; dst
    mov [ebx], eax
    mov [ebx + 4], edx
    pop ebx
    pop ebp
    ret

global __atomic_store_8
__atomic_store_8:
    push ebp
    mov ebp, esp
    push ebx
    mov ecx, [ebp + 12]   ; dst
    mov eax, [ebp + 16]   ; value (passed by pointer)
    mov edx, [eax]
    mov ebx, [eax + 4]
    mov [ecx], eax
    mov [ecx + 4], edx
    pop ebx
    pop ebp
    ret

global __atomic_load
__atomic_load:
    jmp __atomic_load_8

global __atomic_store
__atomic_store:
    jmp __atomic_store_8

global __atomic_fetch_add
__atomic_fetch_add:
    jmp __atomic_fetch_add_8

global __atomic_fetch_sub
__atomic_fetch_sub:
    jmp __atomic_fetch_sub_8
