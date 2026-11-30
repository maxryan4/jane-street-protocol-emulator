# EEP1 instruction set specification

## Architecture

EEP1 is a 16-bit Harvard CPU with separate instruction and data address spaces. Each space has 16-bit word addresses, giving 65,536 addressable 16-bit words (128 KiB). Each instruction occupies one word and takes one clock cycle.

The CPU has eight 16-bit general-purpose registers (`R0` to `R7`), a 16-bit program counter (`PC`) and four one-bit flags (`N`, `Z`, `C` and `V`). Registers and flags start at zero. `PC` holds the word address of the current instruction and advances by one unless a jump replaces it. Results and address calculations wrap to 16 bits.

## Instruction encoding

Read the instruction from bit 15 on the left to bit 0 on the right. The leading bits select the instruction class.

![EEP1 instruction layouts aligned to bits 15 through 0.](images/isa-encoding.svg)

- **Grey** marks fixed bits and unused space. Reserved zero bits must stay zero. Non-zero values in those fields are reserved for expansion.
- **Amber** marks opcodes and selectors. `M` is `MOPC`. `S1` and `S0` are the high and low bits of `SHIFTOPC`.
- **Blue** marks the three-bit register numbers `a`, `b` and `c` for `Ra`, `Rb` and `Rc`.
- **Green** marks immediate values, offsets and the shift count.

Signed immediates are two's complement. `OFFSET` is a signed five-bit value from -16 to 15. `IMM` in ALU and direct memory instructions and `JOFFSET` in jumps are signed eight-bit values from -128 to 127 before extension. `SCNT` is unsigned and ranges from 0 to 15. The `EXT` payload supplies a raw eight-bit pattern.

## ALU instructions

For opcodes 0 to 6, bit 8 selects the register form (`0`) or the immediate form (`1`).

`Op` in the instruction descriptions is `Rb` in the register form or the effective 16-bit immediate in the immediate form. `C` in an expression is the carry flag before the instruction. The register forms of `MOV` and `CMP` encode zero in `c`.

- **`000` `MOV`** copies `Op` to `Ra`. Write `MOV Ra, Rb` or `MOV Ra, #IMM`.
- **`001` `ADD`** computes `Ra + Op`. Write `ADD Rc, Ra, Rb` or `ADD Ra, #IMM`.
- **`010` `SUB`** computes `Ra - Op`. Write `SUB Rc, Ra, Rb` or `SUB Ra, #IMM`.
- **`011` `ADC`** computes `Ra + Op + C`. Write `ADC Rc, Ra, Rb` or `ADC Ra, #IMM`.
- **`100` `SBC`** computes `Ra - Op - (1 - C)`. Write `SBC Rc, Ra, Rb` or `SBC Ra, #IMM`.
- **`101` `AND`** computes `Ra & Op`. Write `AND Rc, Ra, Rb` or `AND Ra, #IMM`.
- **`110` `CMP`** computes `Ra - Op` for the flags and discards the result. Write `CMP Ra, Rb` or `CMP Ra, #IMM`.

`ADD`, `SUB`, `ADC`, `SBC` and `AND` write to `Rc` in the register form and `Ra` in the immediate form. `MOV` and `AND` preserve `C` and `V`.

All ALU instructions update `N` and `Z` from the 16-bit result, including `CMP`. `N` is bit 15 and `Z` is set when the result is zero. Arithmetic sets `C` on an unsigned carry out for addition or when no unsigned borrow is needed for subtraction. It sets `V` when the signed result falls outside -32,768 to 32,767. Other instruction classes preserve all four flags.

### Shifts

With `ALUOPC = 111`, bit 8 supplies the high bit of `SHIFTOPC` and bit 4 supplies the low bit.

All four shifts use the form `mnemonic Ra, Rb, #SCNT`. They read `Rb` and write the result to `Ra`.

- **`00` `LSL`** shifts left and fills low bits with zero.
- **`01` `LSR`** shifts right and fills high bits with zero.
- **`10` `ASR`** shifts right and fills high bits with the original sign bit.
- **`11` `XSR`** has a defined encoding. The exam notes leave its shift operation unspecified.

For non-zero counts, `C` receives the last bit shifted out. The exam notes leave `C` for a count of zero unspecified. `V` is undefined after a shift.

## Memory instructions

Bit 13 (`MOPC`) selects the direction of the 16-bit transfer. Bit 8 selects a register offset (`0`) or a direct address (`1`).

```mermaid
flowchart LR
    memory["Data memory"] -->|"LDR · MOPC = 0"| register["Ra"]
    register -->|"STR · MOPC = 1"| memory
```

- For a **register offset**, use `LDR Ra, [Rb, #OFFSET]` or `STR Ra, [Rb, #OFFSET]`. The address is `Rb + sign_extend(OFFSET)`.
- For a **direct address**, use `LDR Ra, [#IMM]` or `STR Ra, [#IMM]`. The effective 16-bit immediate is the address.

Omitting `#OFFSET` in `[Rb]` encodes a zero offset. A direct address uses the sign-extended eight-bit immediate unless prefixed by `EXT`. For example, `LDR R0, [#-36]` encodes as `0x81DC` and reads word address `0xFFDC`. `STR R0, [#0x66]` encodes as `0xA166` and writes word address `0x0066`.

The direct load example on page 5 of the notes uses `#220`, which is outside the stated signed range. The direct store example uses a base register. The examples here follow the page's encoding and assembly syntax columns.

## Jumps

A taken relative jump sets `PC` to the current instruction's address plus `JOFFSET`. Without `EXT`, the offset is sign-extended from eight bits. If the condition is false, execution continues at `PC + 1`. Assembly takes a numeric offset or a target label, for example `JMP -1` or `JGT LOOP`.

```mermaid
flowchart TD
    condition{"Relative jump condition"}
    condition -->|True| taken["Next PC = PC + JOFFSET"]
    condition -->|False| fallthrough["Next PC = PC + 1"]
```

- **`0000` `JMP`** always jumps. **`0001` `NOOP`** advances to `PC + 1`.
- **`0010` `JEQ`** jumps if `Z = 1`. **`0011` `JNE`** jumps if `Z = 0`.
- **`0100` `JCS`** jumps if `C = 1`. **`0101` `JCC`** jumps if `C = 0`.
- **`0110` `JMI`** jumps if `N = 1`. **`0111` `JPL`** jumps if `N = 0`.
- **`1000` `JGE`** jumps if `N = V`. **`1001` `JLT`** jumps if `N != V`.
- **`1010` `JGT`** jumps if `N = V` and `Z = 0`. **`1011` `JLE`** jumps if `N != V` or `Z = 1`.
- **`1100` `JHI`** jumps if `C = 1` and `Z = 0`. **`1101` `JLS`** jumps if `C = 0` or `Z = 1`.
- **`1110` `JSR`** saves `PC + 1` to `R7` and jumps to `PC + JOFFSET`.
- **`1111` `RET`** sets `PC` to `R7` and ignores `JOFFSET`.

After `SUB` or `CMP`, `JGE`, `JLT`, `JGT` and `JLE` compare the operands as signed values. `JCS`, `JCC`, `JHI` and `JLS` compare them as unsigned values. `RET` takes no assembly operand.

## Immediate extension

`EXT` supplies bits 15 to 8 of the effective operand for the immediately following instruction. That instruction supplies bits 7 to 0 unchanged. This replaces sign extension for immediate ALU instructions, direct loads and stores and jumps that use `JOFFSET`.

```mermaid
flowchart TD
    ext["At 0x0100<br/>EXT 0x23 (0xD023)"] -->|"High byte: 0x23"| offset["JOFFSET = 0x23F0"]
    jump["At 0x0101<br/>JMP 0xF0 (0xC0F0)"] -->|"Low byte: 0xF0"| offset
```

The jump uses offset `0x23F0`, so the target is `0x0101 + 0x23F0 = 0x24F1`. The machine words include the opcode bits. Page 7 of the notes shows `0x2300` and `0x00F0` as contributions to the combined offset.

## Subroutine calling convention

The stack grows towards lower data word addresses. `R6` is an empty stack pointer, so it points to the next free slot. A callee restores `R6` to its entry value before returning.

```mermaid
sequenceDiagram
    participant Caller
    participant Callee
    Caller->>Callee: JSR saves PC + 1 in R7
    Callee-->>Caller: RET loads PC from R7
```

- **`R0` to `R2`** are scratch registers and hold the first three inputs or outputs. The callee may overwrite them.
- **`R3` to `R5`** are persistent. The callee saves any it uses in its stack frame and restores them before returning.
- **`R6`** holds the stack pointer throughout the call.
- **`R7`** holds the return address. The callee saves and restores the incoming value if it will overwrite it, for example with a nested `JSR`.

## Source

Imperial College London, *DECA Spring Term Exam Notes 2024* (`EXAMNOTES23.pdf`), pages 1 to 8.
