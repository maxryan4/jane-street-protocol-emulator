# cpu integration tests: run EEP1 programs through the 4-stage pipeline
import random
from pathlib import Path

import cocotb
import cocotb.triggers

from cpu.eep1 import *


async def cycle(dut):
    dut.clk.value = 0
    await cocotb.triggers.Timer(1, unit="ns")
    dut.clk.value = 1
    await cocotb.triggers.Timer(1, unit="ns")


async def start(dut, program, data=None):
    dut.rst_n.value = 0
    dut.CPEN.value = 1
    dut.mem_access.value = 0
    dut.mem_write.value = 0
    await cycle(dut)  # reset first: a store left in EX by the last program still lands on this edge
    dut.mem_access.value = 1
    dut.mem_write.value = 1
    data = data or {}
    for address in range(256):
        dut.mem_addr.value = address
        dut.imem_write_data.value = program[address] if address < len(program) else 0
        dut.dmem_write_data.value = data.get(address, 0)
        await cycle(dut)
    dut.mem_access.value = 0
    dut.mem_write.value = 0
    await cycle(dut)
    dut.rst_n.value = 1


async def run(dut, program, data=None, cycles=60, frozen=lambda index: False):
    """Returns [(cycle, register, value)] and [(cycle, address, value)] for every write.

    Frozen cycles are not counted: cycle 0 is the first instruction in ID.
    """
    await start(dut, program, data)
    cpu = dut.u_cpu
    reg_writes, mem_writes = [], []
    moved = 0

    for index in range(cycles):
        dut.clk.value = 0
        dut.CPEN.value = int(not frozen(index))
        await cocotb.triggers.Timer(1, unit="ns")
        # everything has settled: record what this clock edge is about to write
        if cpu.ADVANCE.value and cpu.WEN_W.value:
            reg_writes.append((moved, int(cpu.AD_W.value), int(cpu.DIN_W.value)))
        if dut.dmem_wen.value:
            mem_writes.append((moved, int(dut.dmem_addr.value) & 0xFF, int(dut.dmem_din.value)))
        moved += int(cpu.ADVANCE.value)
        dut.clk.value = 1
        await cocotb.triggers.Timer(1, unit="ns")

    return reg_writes, mem_writes


def check_regs(dut, expected):
    for number, value in expected.items():
        actual = int(dut.u_cpu.decode_i.rf.regs[number].value)
        assert actual == value, f"R{number}: expected {value:#06x}, got {actual:#06x}"


async def mem(dut, address):
    dut.CPEN.value = 0
    dut.mem_access.value = 1
    dut.mem_addr.value = address
    await cycle(dut)
    return int(dut.dmem_dout.value)


# ------------------------------------------------------------------ data hazards


@cocotb.test()
async def test_firmware_hex(dut):
    lines = (Path(__file__).parent / "memory" / "firmware.hex").read_text().splitlines()
    words = [line.split("//")[0].strip() for line in lines]
    await run(dut, [int(word, 16) for word in words if word])
    check_regs(dut, {1: 5, 2: 3, 3: 8})


@cocotb.test()
async def test_forwarding(dut):
    await run(dut, [
        alu_imm(MOV, 1, 5),
        alu_imm(ADD, 1, 3),      # Ra from the instruction before
        alu_reg(ADD, 2, 1, 1),   # Ra and Rb
        alu_reg(SUB, 3, 2, 1),   # Ra from one before, Rb from two before
        mov_reg(4, 3),
        alu_reg(ADD, 5, 2, 3),   # two and three before
        mov_reg(0, 4),           # R0 is an ordinary register (and this is not EXT)
        alu_imm(ADD, 0, 1),
        HALT,
    ])
    check_regs(dut, {0: 9, 1: 8, 2: 16, 3: 8, 4: 8, 5: 24})


@cocotb.test()
async def test_newest_value_wins(dut):
    await run(dut, [
        alu_imm(MOV, 1, 1),
        alu_imm(MOV, 1, 2),
        alu_imm(MOV, 1, 3),
        mov_reg(2, 1),
        HALT,
    ])
    check_regs(dut, {1: 3, 2: 3})


@cocotb.test()
async def test_load_then_use(dut):
    reg_writes, _ = await run(dut, [
        alu_imm(MOV, 2, 0x10),
        ldr(3, 2, 0),            # address from the instruction before
        alu_reg(ADD, 4, 3, 3),   # load then use
        ldr(5, 2, 1),
        ldr(6, 5, 0),            # load then use as an address
        mov_reg(1, 5),           # load, one instruction, then use
        HALT,
    ], data={0x10: 0x1234, 0x11: 0x0020, 0x20: 0xBEEF})
    check_regs(dut, {1: 0x0020, 3: 0x1234, 4: 0x2468, 5: 0x0020, 6: 0xBEEF})
    cycles = [index for index, _, _ in reg_writes]
    assert cycles == list(range(cycles[0], cycles[0] + 6)), f"pipeline stalled: {cycles}"


@cocotb.test()
async def test_load_store(dut):
    await run(dut, [
        alu_imm(MOV, 2, 0x10),
        ldr(3, 2, 0),
        store(3, 2, 3),          # STR data straight from a load
        ldr(4, 2, 3),            # load straight after a store to the same address
        alu_imm(ADD, 4, 1),
        store(4, 2, -1),         # STR data straight from the ALU
        ldr_abs(5, 0x0F),
        store_abs(5, 0x40),
        HALT,
    ], data={0x10: 0x1234})
    check_regs(dut, {3: 0x1234, 4: 0x1235, 5: 0x1235})
    assert [await mem(dut, address) for address in (0x13, 0x0F, 0x40)] == [0x1234, 0x1235, 0x1235]


# ------------------------------------------------------------------ jumps


@cocotb.test()
async def test_taken_jump_flushes_and_costs_one_cycle(dut):
    reg_writes, mem_writes = await run(dut, [
        alu_imm(MOV, 1, 1),
        jump(JMP, 3),
        alu_imm(MOV, 1, 99),     # never runs
        store(1, 1, 0),          # never runs
        alu_imm(MOV, 2, 2),
        jump(JNE, 2),            # taken
        store(1, 1, 0),          # never runs
        alu_imm(MOV, 3, 3),
        jump(JEQ, 2),            # not taken
        alu_imm(MOV, 4, 4),
        HALT,
    ])
    check_regs(dut, {1: 1, 2: 2, 3: 3, 4: 4})
    assert mem_writes == []
    cycles = [index for index, _, _ in reg_writes]
    gaps = [after - before for before, after in zip(cycles, cycles[1:])]
    assert gaps == [3, 3, 2], f"taken, taken, not taken: {gaps}"


@cocotb.test()
async def test_loop(dut):
    await run(dut, [
        alu_imm(MOV, 1, 0),
        alu_imm(MOV, 2, 5),
        alu_imm(ADD, 1, 1),
        alu_imm(SUB, 2, 1),
        jump(JNE, -2),
        HALT,
    ])
    check_regs(dut, {1: 5, 2: 0})


@cocotb.test()
async def test_jsr_ret(dut):
    await run(dut, [
        alu_imm(MOV, 1, 0),
        jump(JSR, 4),
        alu_imm(ADD, 1, 1),
        HALT,
        alu_imm(MOV, 1, 99),     # never runs
        alu_imm(MOV, 1, 10),
        jump(RET),
        alu_imm(MOV, 1, 99),     # never runs
    ])
    check_regs(dut, {1: 11, 7: 2})


@cocotb.test()
async def test_ret_forwards_r7(dut):
    await run(dut, [
        alu_imm(MOV, 1, 0),
        jump(JSR, 2),            # straight to RET
        alu_imm(MOV, 7, 6),
        jump(RET),               # R7 = 2 the first time, 6 (just written) the second
        alu_imm(MOV, 1, 99),     # never runs
        alu_imm(MOV, 1, 99),     # never runs
        alu_imm(ADD, 1, 7),
        HALT,
    ])
    check_regs(dut, {1: 7, 7: 6})


@cocotb.test()
async def test_signed_and_unsigned_jumps(dut):
    pairs = [(5, 5), (5, 6), (6, 5), (-1, 1), (1, -1), (-32768, 1), (32767, -1), (-5, -6)]
    tests = {
        JEQ: lambda x, y: x == y, JNE: lambda x, y: x != y,
        JGE: lambda x, y: x >= y, JLT: lambda x, y: x < y,
        JGT: lambda x, y: x > y, JLE: lambda x, y: x <= y,
        JCS: lambda x, y: x & 0xFFFF >= y & 0xFFFF, JCC: lambda x, y: x & 0xFFFF < y & 0xFFFF,
        JHI: lambda x, y: x & 0xFFFF > y & 0xFFFF, JLS: lambda x, y: x & 0xFFFF <= y & 0xFFFF,
    }
    for x, y in pairs:
        for cond, expected in tests.items():
            await run(dut, [
                alu_imm(MOV, 3, 1),
                ext((x >> 8) & 0xFF), alu_imm(MOV, 1, x),
                ext((y >> 8) & 0xFF), alu_imm(MOV, 2, y),
                cmp_reg(1, 2),
                jump(cond, 2),
                alu_imm(MOV, 3, 0),
                HALT,
            ], cycles=20)
            check_regs(dut, {3: int(expected(x, y))})


# ------------------------------------------------------------------ EXT, flags, shifts


@cocotb.test()
async def test_ext_extends_next_immediate_only(dut):
    await run(dut, [
        ext(0x12),
        alu_imm(MOV, 2, 0x34),
        alu_imm(MOV, 3, 0x80),   # sign-extended again
        ext(0xAB),
        alu_imm(ADD, 3, 0xCD),
        alu_imm(MOV, 4, 0x01),
        HALT,
    ])
    check_regs(dut, {2: 0x1234, 3: 0xAB4D, 4: 0x0001})


@cocotb.test()
async def test_ext_on_the_wrong_path_is_dropped(dut):
    await run(dut, [
        jump(JMP, 2),
        ext(0x12),               # fetched, then flushed
        alu_imm(MOV, 1, 0x34),
        HALT,
    ])
    check_regs(dut, {1: 0x0034})


@cocotb.test()
async def test_ext_extends_a_jump(dut):
    await run(dut, [
        jump(JMP, 3),
        alu_imm(MOV, 1, 1),
        HALT,
        ext(0xFF),
        jump(JMP, 0xFD),         # -3, back to address 1
    ])
    check_regs(dut, {1: 1})


@cocotb.test()
async def test_carry_chain(dut):
    await run(dut, [
        ext(0xFF),
        alu_imm(MOV, 1, 0xFF),
        alu_imm(MOV, 2, 0),
        alu_imm(ADD, 1, 1),      # C = 1
        alu_imm(MOV, 3, 7),      # MOV and AND leave C alone
        alu_imm(AND, 3, 3),
        alu_imm(ADC, 2, 0),
        alu_imm(SUB, 1, 1),      # borrow: C = 0
        alu_imm(SBC, 2, 0),
        HALT,
    ])
    check_regs(dut, {1: 0xFFFF, 2: 0, 3: 3})


@cocotb.test()
async def test_shifts(dut):
    await run(dut, [
        alu_imm(MOV, 2, 0x81),
        shift(LSR, 1, 2, 4),
        shift(LSL, 3, 2, 4),
        shift(ASR, 4, 2, 4),
        shift(LSR, 5, 2, 1),     # C = 1
        shift(XSR, 5, 5, 1),     # C comes in at the top
        HALT,
    ])
    check_regs(dut, {1: 0x0FF8, 2: 0xFF81, 3: 0xF810, 4: 0xFFF8, 5: 0xBFE0})


# ------------------------------------------------------------------ freezing


@cocotb.test()
async def test_load_survives_a_freeze(dut):
    program = [
        alu_imm(MOV, 2, 0x10),
        ldr(3, 2, 0),
        ldr(4, 2, 1),
        alu_reg(ADD, 5, 3, 4),
        store(5, 2, 2),
        HALT,
    ]
    for first in range(10):
        for length in (1, 2, 5):
            await run(dut, program, data={0x10: 0x0100, 0x11: 0x0023},
                      frozen=lambda index: first <= index < first + length)
            check_regs(dut, {3: 0x0100, 4: 0x0023, 5: 0x0123})
            assert await mem(dut, 0x12) == 0x0123


# ------------------------------------------------------------------ random programs


def predict(program, data, cycles):
    """What run() should return: one cycle per instruction, plus one per taken jump."""
    model = Model(program, data)
    reg_writes, mem_writes = [], []
    now = 0  # cycle in which this instruction is in ID
    while now < cycles:
        regs_before, mems_before = len(model.reg_writes), len(model.mem_writes)
        model.step()
        mem_writes += [(now + 1, *write) for write in model.mem_writes[mems_before:]]  # EX
        reg_writes += [(now + 2, *write) for write in model.reg_writes[regs_before:]]  # WB
        now += 2 if model.taken else 1
    return [write for write in reg_writes if write[0] < cycles], [write for write in mem_writes if write[0] < cycles]


def check_writes(name, actual, expected):
    for got, want in zip(actual, expected):
        assert got == want, f"{name} write: expected (cycle, where, value) {want}, got {got}"
    assert len(actual) == len(expected), f"{name} writes: expected {len(expected)}, got {len(actual)}"


def random_program(rng):
    # give every register a value, then fill the rest of memory
    program = []
    for number in range(8):
        program += [ext(rng.randrange(256)), alu_imm(MOV, number, rng.randrange(256))]

    # few registers and few addresses, so that hazards are common
    pool = rng.sample(range(8), rng.choice([2, 3, 8]))
    reg = lambda: rng.choice(pool)
    byte = lambda: rng.choice([0, 1, 0xFF, 0x7F, 0x80, rng.randrange(256)])
    kinds = {
        lambda: alu_imm(rng.randrange(7), reg(), byte()): 5,
        lambda: alu_reg(rng.randrange(1, 7), reg(), reg(), reg()): 5,
        lambda: mov_reg(reg(), reg()): 1,
        lambda: shift(rng.randrange(4), reg(), reg(), rng.randrange(16)): 3,
        lambda: ldr(reg(), reg(), rng.randrange(32)): 2,
        lambda: ldr_abs(reg(), rng.randrange(4)): 2,
        lambda: store(reg(), reg(), rng.randrange(32)): 2,
        lambda: store_abs(reg(), rng.randrange(4)): 2,
        lambda: jump(rng.randrange(16), rng.randrange(2, 9)): 4,
        lambda: jump(rng.randrange(2, 14), rng.randrange(-8, -1)): 1,
        lambda: ext(byte()): 2,
    }
    choices, weights = list(kinds), list(kinds.values())
    while len(program) < 256:
        program.append(rng.choices(choices, weights)[0]())
    return program


@cocotb.test()
async def test_random_programs_match_the_model(dut):
    CYCLES = 600
    total = 0
    for seed in range(150):
        rng = random.Random(seed)
        program = random_program(rng)
        data = {address: rng.randrange(0x10000) for address in range(256)}
        freeze_chance = rng.choice([0, 0.1, 0.5])
        freezes = [rng.random() < freeze_chance for _ in range(CYCLES)]

        reg_writes, mem_writes = await run(dut, program, data, CYCLES, lambda index: freezes[index])

        # same values, same order, same cycle
        want_regs, want_mems = predict(program, data, freezes.count(False))
        check_writes(f"seed {seed}: register", reg_writes, want_regs)
        check_writes(f"seed {seed}: memory", mem_writes, want_mems)
        total += len(reg_writes) + len(mem_writes)
    dut._log.info(f"compared {total} writes")
    assert total > 10000
