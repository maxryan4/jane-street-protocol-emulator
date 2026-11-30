import cocotb
import cocotb.triggers


CTRL = 0x00
STATUS = 0x01
CLKDIV = 0x02
TXDATA = 0x03
RXDATA = 0x04
SIDEPIN = 0x05
IMEM = 0x10


async def pio_cycle(dut, *, rst_n=1, addr=None, write=None, pin_in=0):
    dut.clk.value = 0
    dut.rst_n.value = rst_n
    dut.pin_in.value = pin_in
    dut.host_valid.value = int(addr is not None)
    dut.host_addr.value = addr or 0
    dut.host_write.value = int(write is not None)
    dut.host_wdata.value = write or 0
    await cocotb.triggers.Timer(1, unit="ns")

    read = addr is not None and write is None
    # imem readback is available after the edge and rxdata before it
    data = int(dut.host_rdata.value) if read and addr < IMEM else None
    dut.clk.value = 1
    await cocotb.triggers.Timer(1, unit="ns")

    if read and addr >= IMEM:
        return int(dut.host_rdata.value)

    return data


def pin_state(dut):
    return int(dut.pin_out.value), int(dut.pin_oe.value)


async def load_program(dut, words):
    for slot, instruction in enumerate(words):
        await pio_cycle(dut, addr=IMEM + slot, write=instruction)


@cocotb.test()
@cocotb.parametrize(divider=[0, 1])
async def test_square_wave(dut, divider):
    await pio_cycle(dut, rst_n=0)

    program = [0x0041, 0x0401, 0x0000, 0x2001]
    await load_program(dut, program)
    assert [await pio_cycle(dut, addr=IMEM + slot) for slot in range(len(program))] == program

    await pio_cycle(dut, addr=CLKDIV, write=divider)
    await pio_cycle(dut, addr=CTRL, write=1)
    assert pin_state(dut) == (0, 0), "pins changed on the start edge"

    previous = (0, 0)
    for tick, value in enumerate([0, 1, 1, 0, 0, 1, 1, 0], start=1):
        for _ in range(divider):
            await pio_cycle(dut)
            assert pin_state(dut) == previous, f"pins changed before tick {tick}"

        await pio_cycle(dut)
        previous = (value, 1)
        assert pin_state(dut) == previous, f"incorrect output at tick {tick}"


@cocotb.test()
async def test_stop_reload_and_restart(dut):
    await pio_cycle(dut, rst_n=0)
    await pio_cycle(dut, addr=IMEM, write=0x0001)
    await pio_cycle(dut, addr=CTRL, write=1)

    await pio_cycle(dut, addr=CTRL, write=0)
    assert pin_state(dut) == (0, 0), "an instruction ran on the stop edge"

    await load_program(dut, [0x0041, 0x2001])
    await pio_cycle(dut, addr=CLKDIV, write=1)
    await pio_cycle(dut, addr=SIDEPIN, write=0xFFF9)
    assert await pio_cycle(dut, addr=SIDEPIN) == 1
    await pio_cycle(dut, addr=CTRL, write=1)
    await pio_cycle(dut, addr=CLKDIV, write=0)
    await pio_cycle(dut, addr=IMEM, write=0x0001)
    assert pin_state(dut) == (0, 1), "restart did not execute the reloaded slot 0"

    await pio_cycle(dut, addr=SIDEPIN, write=7)
    for addr, expected in [(CLKDIV, 1), (IMEM, 0x0041), (SIDEPIN, 1)]:
        assert await pio_cycle(dut, addr=addr) == expected, f"register {addr:#04x} changed while running"

    await pio_cycle(dut, addr=CTRL, write=0)
    assert await pio_cycle(dut, addr=CTRL) == 0
    assert pin_state(dut) == (0, 1), "stop changed the pin configuration"


@cocotb.test()
@cocotb.parametrize(instruction=[0xE300, 0x4310, 0x6308, 0x8308, 0xA301, 0xC301])
async def test_fault_and_restart(dut, instruction):
    await pio_cycle(dut, rst_n=0)
    await pio_cycle(dut, addr=IMEM, write=instruction)
    await pio_cycle(dut, addr=CTRL, write=1)
    await pio_cycle(dut)

    assert await pio_cycle(dut, addr=CTRL) == 0
    assert await pio_cycle(dut, addr=STATUS) == 0x001A
    assert pin_state(dut) == (0, 0), "a faulting instruction wrote a pin"

    await pio_cycle(dut, addr=IMEM, write=0x2000)
    await pio_cycle(dut, addr=CTRL, write=1)
    assert await pio_cycle(dut, addr=STATUS) == 0x000A, "restart did not clear the fault"


@cocotb.test()
async def test_wait_for_synchronised_pin(dut):
    await pio_cycle(dut, rst_n=0)
    # enable pin 0, wait for pin 3 high with side-set and one delay tick, then clear pin 0
    await load_program(dut, [0x0041, 0x4707, 0x0000, 0x2003])
    await pio_cycle(dut, addr=CTRL, write=1)

    for _ in range(4):
        await pio_cycle(dut, pin_in=0x04)
        assert pin_state(dut) == (0, 1), "WAIT reacted to pin 2"

    for tick, expected in enumerate([0, 0, 1, 1, 0], start=1):
        await pio_cycle(dut, pin_in=0x08)
        assert pin_state(dut) == (expected, 1), f"wrong pin state {tick} ticks after pin 3 went high"


@cocotb.test()
async def test_serial_loopback(dut):
    await pio_cycle(dut, rst_n=0)
    # enable data and clock pins, pull a word, then clock out and sample 16 bits before pushing
    await load_program(dut, [0x0041, 0x0049, 0xC000, 0x008F, 0x8A00, 0x6302, 0x2044, 0xA000, 0x2008])
    await pio_cycle(dut, addr=SIDEPIN, write=1)

    word = 0xB2D6
    await pio_cycle(dut, addr=TXDATA, write=word)
    await pio_cycle(dut, addr=CTRL, write=1)

    # four setup ticks, five ticks per bit, one final push
    expected_clock = [0] * 4 + [0, 0, 0, 1, 1] * 16 + [1]
    outputs = []
    for _ in expected_clock:
        # loop data output on pin 0 back to input pin 2
        await pio_cycle(dut, pin_in=(int(dut.pin_out.value) & 1) << 2)
        outputs.append(pin_state(dut))

    assert [(pin_out >> 1) & 1 for pin_out, _ in outputs] == expected_clock
    # first rising edge on tick eight, then every five ticks
    samples = outputs[7::5]
    assert all(pin_oe == 3 for _, pin_oe in samples), "both serial pins must be driving"
    expected_bits = [(word >> bit) & 1 for bit in range(15, -1, -1)]
    assert [pin_out & 1 for pin_out, _ in samples] == expected_bits

    assert await pio_cycle(dut, addr=RXDATA) == word
    assert await pio_cycle(dut, addr=STATUS) == 0x000A


@cocotb.test()
async def test_pull_stalls_on_empty_tx(dut):
    await pio_cycle(dut, rst_n=0)
    await load_program(dut, [0xC300, 0x8200, 0x2000])
    await pio_cycle(dut, addr=SIDEPIN, write=1)
    await pio_cycle(dut, addr=CTRL, write=1)

    assert await pio_cycle(dut, addr=STATUS) == 0x000A
    assert dut.pin_out.value == 0, "PULL did not stall on empty TX"
    await pio_cycle(dut, addr=TXDATA, write=0x8000)
    assert dut.pin_out.value == 0, "PULL ran on the host write edge"

    await pio_cycle(dut)
    assert dut.pin_out.value == 2, "side-set did not run when PULL retried"
    await pio_cycle(dut)
    assert dut.pin_out.value == 1, "OUT did not send the MSB and clear the side pin"


@cocotb.test()
async def test_push_stalls_on_full_rx(dut):
    await pio_cycle(dut, rst_n=0)
    await load_program(dut, [0x6200, 0xA300, 0x2000])
    await pio_cycle(dut, addr=SIDEPIN, write=1, pin_in=1)
    await pio_cycle(dut, addr=CTRL, write=1, pin_in=1)

    # read three input bits while leaving room for only two pushes
    for pin_in in [1, 0, 0, 0, 1, 1, 1]:
        await pio_cycle(dut, pin_in=pin_in)

    assert await pio_cycle(dut, addr=STATUS) == 0x0006
    assert dut.pin_out.value == 0, "PUSH did not stall on full RX"
    assert await pio_cycle(dut, addr=RXDATA) == 1
    assert dut.pin_out.value == 0, "PUSH ran on the host read edge"

    await pio_cycle(dut)
    assert dut.pin_out.value == 2, "side-set did not run when PUSH retried"

    await pio_cycle(dut, addr=CTRL, write=0)
    assert [await pio_cycle(dut, addr=RXDATA) for _ in range(3)] == [0, 1, 0]
    assert await pio_cycle(dut, addr=STATUS) == 0x000A
