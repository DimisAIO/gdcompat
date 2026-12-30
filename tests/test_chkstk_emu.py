#!/usr/bin/env python3
"""Runs ___chkstk_darwin from the built dylib in an ARM64 emulator.

usage: python3 tests/test_chkstk_emu.py build/libgdsys.dylib
"""
import sys

import lief
from unicorn import UC_ARCH_ARM64, UC_HOOK_MEM_READ, UC_MODE_ARM, Uc, UcError
from unicorn import arm64_const as arm

binary = lief.MachO.parse(sys.argv[1]).at(0)
text = binary.get_section("__text")
start = binary.get_symbol("___chkstk_darwin").value
code = bytes(binary.get_content_from_virtual_address(start, text.virtual_address + text.size - start))
CODE, RETURN, STACK_TOP = 0x100000, 0x200000, 0x800000


def run(size, stack_bytes):
    cpu = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
    cpu.mem_map(CODE, 0x4000)
    cpu.mem_write(CODE, code)
    cpu.mem_map(RETURN, 0x4000)
    cpu.mem_map(STACK_TOP - stack_bytes, stack_bytes)  # below this: unmapped "guard page"
    sp = STACK_TOP - 0x100
    registers = {getattr(arm, f"UC_ARM64_REG_X{i}"): 0x5000 + i for i in range(29)}
    registers[arm.UC_ARM64_REG_X9] = size
    for register, value in registers.items():
        cpu.reg_write(register, value)
    cpu.reg_write(arm.UC_ARM64_REG_SP, sp)
    cpu.reg_write(arm.UC_ARM64_REG_X30, RETURN)
    reads = []
    cpu.hook_add(UC_HOOK_MEM_READ, lambda uc, access, address, *rest: reads.append(address))
    cpu.emu_start(CODE, RETURN, count=100000)
    probes = reads[:-2]  # the last two reads restore x10/x11
    assert probes[-1] == sp - size, "did not probe the bottom of the frame"
    assert max(a - b for a, b in zip([sp] + probes, probes)) <= 0x1000, "skipped a page"
    assert cpu.reg_read(arm.UC_ARM64_REG_SP) == sp, "sp changed"
    for register, value in registers.items():
        assert cpu.reg_read(register) == value, "a register was not preserved"


# The seven frame sizes used by the game, plus page boundaries.
for frame in (1, 4096, 4097, 4272, 6576, 6912, 9760, 10272, 23440, 68640):
    run(frame, 0x80000)
try:
    run(68640, 0x4000)
except UcError:
    print("chkstk: all checks passed")
else:
    sys.exit("chkstk: a stack overflow did not fault")
