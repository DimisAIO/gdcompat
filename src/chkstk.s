
/*
 * Copyright (c) 2012 Apple Computer, Inc. All rights reserved.
 *
 * @APPLE_LICENSE_HEADER_START@
 *
 * This file contains Original Code and/or Modifications of Original Code
 * as defined in and that are subject to the Apple Public Source License
 * Version 2.0 (the 'License'). You may not use this file except in
 * compliance with the License. Please obtain a copy of the License at
 * http://www.opensource.apple.com/apsl/ and read it before using this
 * file.
 *
 * The Original Code and all software distributed under the License are
 * distributed on an 'AS IS' basis, WITHOUT WARRANTY OF ANY KIND, EITHER
 * EXPRESS OR IMPLIED, AND APPLE HEREBY DISCLAIMS ALL SUCH WARRANTIES,
 * INCLUDING WITHOUT LIMITATION, ANY WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE, QUIET ENJOYMENT OR NON-INFRINGEMENT.
 * Please see the License for the specific language governing rights and
 * limitations under the License.
 *
 * @APPLE_LICENSE_HEADER_END@
 */
// Modified 2026-12-30: adapted from the arm64 ___chkstk_darwin in libpthread
// (src/pthread_asm.s). Removed the pthread stack-bounds fast path; always probes.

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
