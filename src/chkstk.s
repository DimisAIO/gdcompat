// ___chkstk_darwin for iOS < 13 (arm64).
//
// ABI (see Apple's libpthread, src/pthread_asm.s):
//   x9 holds the allocation size in bytes. The routine does NOT move sp.
//   x10/x11 must be preserved (they are saved in the red zone).
//   x16, x17 and the condition flags may be clobbered.
//
// This version always probes one page at a time. It is slightly slower than
// Apple's fast path, but it does not depend on private struct pthread offsets.
        .section __TEXT,__text,regular,pure_instructions
        .globl  ___chkstk_darwin
        .p2align 2
___chkstk_darwin:
        stp     x10, x11, [sp, #-16]
        mov     x10, sp
        mov     x11, x9
        b       2f
1:      sub     x10, x10, #0x1000
        ldr     xzr, [x10]              // touch the page (faults on a guard page)
        sub     x11, x11, #0x1000
2:      cmp     x11, #0x1000
        b.hi    1b
        sub     x10, x10, x11
        ldr     xzr, [x10]              // lowest address of the new frame
        ldp     x10, x11, [sp, #-16]
        ret
