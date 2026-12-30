# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import os

import cocotb
from cocotb.triggers import Timer

from cpu.eep1 import HALT, MOV, alu_imm, ext, ldr, ldr_abs, store, store_abs


async def cycle(dut):
    dut.clk.value = 0
    await Timer(5, unit="ns")
    dut.clk.value = 1
    await Timer(5, unit="ns")


@cocotb.test()
async def test_project(dut):
    program = [
        ext(1), alu_imm(MOV, 1, 0x10),
        alu_imm(MOV, 2, 0x41), store(2, 1, 0),
        alu_imm(MOV, 2, 1), store(2, 1, 1),
        ext(0x20), alu_imm(MOV, 2, 2), store(2, 1, 2),
        ldr(3, 1, 0), store_abs(3, 0x20),
        ldr(3, 1, 1), store_abs(3, 0x21),
        ext(1), alu_imm(MOV, 1, 0),
        ldr(3, 1, 1), store_abs(3, 0x22),
        ldr_abs(4, 0x20), ldr_abs(5, 0x21), ldr_abs(6, 0x22),
        alu_imm(MOV, 2, 1), store(2, 1, 0),
        HALT,
    ]

    dut.ena.value = 1
    dut.ui_in.value = 1
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    dut.clk.value = 0
    await cycle(dut)
    dut.rst_n.value = 1
    await cycle(dut)

    for word in program:
        for bit in range(15, -1, -1):
            dut.ui_in.value = 1 | (((word >> bit) & 1) << 1) | 4
            await cycle(dut)
        dut.ui_in.value = 1
        await cycle(dut)

    dut.ui_in.value = 0
    for _ in range(80):
        await cycle(dut)

    if os.environ.get("GATES") != "yes":
        regs = dut.user_project.top_i.cpu_i.decode_i.rf.regs
        assert int(regs[4].value) == 0x0041
        assert int(regs[5].value) == 0x0001
        assert int(regs[6].value) == 0x000A
    assert int(dut.uio_oe.value) & 1 == 1
    assert int(dut.uio_out.value) & 1 == 1
