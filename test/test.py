# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

from cpu.eep1 import HALT, MOV, alu_imm, ext, ldr, store, store_abs


@cocotb.test(skip=os.environ.get("GATES") == "yes")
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
        alu_imm(MOV, 2, 1), store(2, 1, 0),
        HALT,
    ]

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    dut.clk.value = 0
    await Timer(1, unit="ns")

    memory = dut.user_project.top_i.codemem_i.mem
    for address in range(256):
        memory[address].value = program[address] if address < len(program) else HALT

    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 80)
    await Timer(1, unit="ns")

    data = dut.user_project.top_i.datamem_i.mem
    assert int(data[0x20].value) == 0x0041
    assert int(data[0x21].value) == 0x0001
    assert int(data[0x22].value) == 0x000A
    assert int(dut.uio_oe.value) & 1 == 1
    assert int(dut.uio_out.value) & 1 == 1
