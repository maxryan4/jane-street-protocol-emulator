# arithmetic and logic tests: random operands against the reference model
import random

import cocotb
import cocotb.triggers

from cpu.eep1 import *

EDGES = [0, 1, 0x7FFF, 0x8000, 0xFFFF]


async def check(dut, op, a, b, carry, count=0, kind=0, use_imm=0):
    dut.aluopc.value = op
    dut.ra.value = a
    dut.rb.value = b if not use_imm else ~b & 0xFFFF
    dut.imm.value = b if use_imm else ~b & 0xFFFF
    dut.op2sel.value = use_imm
    dut.flagcin.value = carry
    dut.scnt.value = count
    dut.shiftopc.value = kind
    await cocotb.triggers.Timer(1, unit="ns")

    model = Model([])
    model.c = carry
    if op == 7:
        model.step_shift(0, b, kind, count)
    else:
        model.step_alu(SUB if op == CMP else op, 0, 0, a, b)

    where = f"op {op} kind {kind} a {a:#06x} b {b:#06x} count {count} carry {carry}"
    assert int(dut.out.value) == model.regs[0], where
    if op not in (MOV, AND):  # these leave C and V alone, so the ALU's values are not used
        assert (int(dut.flagc.value), int(dut.flagv.value)) == (model.c, model.v), where


@cocotb.test()
async def test_arithmetic_and_logic(dut):
    rng = random.Random(1)
    pairs = [(a, b) for a in EDGES for b in EDGES]
    pairs += [(rng.randrange(0x10000), rng.randrange(0x10000)) for _ in range(200)]
    for op in range(7):
        for a, b in pairs:
            for carry in (0, 1):
                for use_imm in (0, 1):
                    await check(dut, op, a, b, carry, use_imm=use_imm)


@cocotb.test()
async def test_shifts(dut):
    rng = random.Random(2)
    values = EDGES + [rng.randrange(0x10000) for _ in range(20)]
    for kind in range(4):
        for count in range(16):
            for value in values:
                for carry in (0, 1):
                    await check(dut, 7, rng.randrange(0x10000), value, carry, count, kind)
