# EEP1 instruction encoders and a reference model, used by the cpu tests
#
# The model executes one instruction at a time with no pipeline, so any difference
# between it and the RTL is a hazard or decoding bug.

MOV, ADD, SUB, ADC, SBC, AND, CMP = range(7)
LSL, LSR, ASR, XSR = range(4)
JMP, NEVER, JEQ, JNE, JCS, JCC, JMI, JPL, JGE, JLT, JGT, JLE, JHI, JLS, JSR, RET = range(16)


def alu_imm(op, ra, imm):
    return (op << 12) | (ra << 9) | 0x100 | (imm & 0xFF)


def alu_reg(op, rc, ra, rb):  # Rc := Ra op Rb
    return (op << 12) | (ra << 9) | (rb << 5) | (rc << 2)


def mov_reg(ra, rb):
    return (ra << 9) | (rb << 5)


def cmp_reg(ra, rb):
    return (CMP << 12) | (ra << 9) | (rb << 5)


def shift(kind, ra, rb, count):  # Ra := Rb shifted by count
    return 0x7000 | (ra << 9) | ((kind >> 1) << 8) | (rb << 5) | ((kind & 1) << 4) | count


def jump(cond, offset=0):
    return 0xC000 | (cond << 8) | (offset & 0xFF)


def ldr(ra, rb, offset):
    return 0x8000 | (ra << 9) | (rb << 5) | (offset & 0x1F)


def ldr_abs(ra, address):
    return 0x8000 | (ra << 9) | 0x100 | (address & 0xFF)


def store(ra, rb, offset):
    return 0xA000 | (ra << 9) | (rb << 5) | (offset & 0x1F)


def store_abs(ra, address):
    return 0xA000 | (ra << 9) | 0x100 | (address & 0xFF)


def ext(high):
    return 0xD000 | (high & 0xFF)


HALT = jump(JMP, 0)


def signed(value, bits):
    value &= (1 << bits) - 1
    return value - (1 << bits) if value >> (bits - 1) else value


class Model:
    def __init__(self, program, data=None):
        self.code = list(program) + [0] * (256 - len(program))
        self.mem = [0] * 256
        for address, word in (data or {}).items():
            self.mem[address] = word
        self.regs = [None] * 8
        self.pc = 0
        self.n = self.z = self.c = self.v = 0
        self.ext = None
        self.taken = False    # the last instruction was a taken jump
        self.reg_writes = []  # (register, value), in program order
        self.mem_writes = []  # (address, value), in program order

    def write_reg(self, number, value):
        self.regs[number] = value & 0xFFFF
        self.reg_writes.append((number, value & 0xFFFF))

    def condition(self, cond):
        return [
            True, False,
            self.z, not self.z,
            self.c, not self.c,
            self.n, not self.n,
            self.n == self.v, self.n != self.v,
            not self.z and self.n == self.v, self.z or self.n != self.v,
            self.c and not self.z, not self.c or self.z,
            True, True,
        ][cond]

    def step(self):
        ins = self.code[self.pc & 0xFF]
        next_pc = self.pc + 1
        a, b, c = (ins >> 9) & 7, (ins >> 5) & 7, (ins >> 2) & 7
        use_imm = (ins >> 8) & 1
        imm8 = signed(ins, 8) if self.ext is None else (self.ext << 8) | (ins & 0xFF)
        self.ext = None
        self.taken = False
        kind = ins >> 12

        if kind == 7:
            self.step_shift(a, self.regs[b], (use_imm << 1) | ((ins >> 4) & 1), ins & 15)
        elif kind < 7:
            self.step_alu(kind, a, a if use_imm else c, self.regs[a], imm8 if use_imm else self.regs[b])
        elif kind in (8, 9, 10, 11):
            address = (imm8 if use_imm else self.regs[b] + signed(ins, 5)) & 0xFF
            if kind < 10:
                self.write_reg(a, self.mem[address])
            else:
                self.mem[address] = self.regs[a]
                self.mem_writes.append((address, self.regs[a]))
        elif kind == 12:
            cond = (ins >> 8) & 15
            if self.condition(cond):
                self.taken = True
                next_pc = self.regs[7] if cond == RET else self.pc + imm8
            if cond == JSR:
                self.write_reg(7, self.pc + 1)
        elif ins >> 8 == 0xD0:
            self.ext = ins & 0xFF

        self.pc = next_pc & 0xFFFF

    def step_alu(self, op, a, dest, x, y):
        y &= 0xFFFF
        if op == MOV:
            result = y
            dest = a
        elif op == AND:
            result = x & y
        else:
            carry_in = {ADD: 0, SUB: 1, CMP: 1}.get(op, self.c)
            if op in (SUB, SBC, CMP):
                y ^= 0xFFFF
            total = x + y + carry_in
            result = total & 0xFFFF
            self.c = total >> 16
            self.v = int(signed(x, 16) + signed(y, 16) + carry_in != signed(result, 16))
        self.n, self.z = result >> 15, int(result == 0)
        if op != CMP:
            self.write_reg(dest, result)

    def step_shift(self, a, value, kind, count):
        for _ in range(count):  # one place at a time
            if kind == LSL:
                carry, value = value >> 15, (value << 1) & 0xFFFF
            else:
                top = {LSR: 0, ASR: value >> 15, XSR: self.c}[kind]
                carry, value = value & 1, (value >> 1) | (top << 15)
            if kind != XSR:
                self.c = carry
        if kind == XSR and count:
            self.c = carry
        self.n, self.z, self.v = value >> 15, int(value == 0), 0
        self.write_reg(a, value)
