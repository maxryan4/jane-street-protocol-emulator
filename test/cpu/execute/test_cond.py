# jump condition tests: every condition with every flag combination
import cocotb
import cocotb.triggers

from cpu.eep1 import *


@cocotb.test()
async def test_every_condition(dut):
    model = Model([])
    for flags in range(16):
        model.n, model.z, model.c, model.v = (flags >> 3) & 1, (flags >> 2) & 1, (flags >> 1) & 1, flags & 1
        dut.FLAGN.value, dut.FLAGZ.value = model.n, model.z
        dut.FLAGC.value, dut.FLAGV.value = model.c, model.v
        for cond in range(16):
            dut.JMPCOND.value = cond
            await cocotb.triggers.Timer(1, unit="ns")
            taken = bool(dut.JUMP.value) or bool(dut.RET.value)
            assert taken == bool(model.condition(cond)), f"cond {cond} flags NZCV {flags:04b}"
            assert bool(dut.RET.value) == (cond == RET)
