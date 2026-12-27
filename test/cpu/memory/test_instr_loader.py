import cocotb
from cocotb.triggers import Timer


async def cycle(dut, *, rst_n=1, load=1, valid=0, data=0):
    dut.clk.value = 0
    dut.rst_n.value = rst_n
    dut.load.value = load
    dut.serial_valid.value = valid
    dut.serial_data.value = data
    await Timer(1, unit="ns")
    write = None
    if dut.write_en.value:
        write = (int(dut.write_addr.value), int(dut.write_data.value))
    dut.clk.value = 1
    await Timer(1, unit="ns")
    return write


async def send_word(dut, word, address, pause=False):
    for bit in range(15, -1, -1):
        if pause and bit % 3 == 0:
            assert await cycle(dut, data=1) is None
        write = await cycle(dut, valid=1, data=(word >> bit) & 1)
        expected = (address, word) if bit == 0 else None
        assert write == expected, f"bit {bit}: expected {expected}, got {write}"


@cocotb.test()
async def test_words_and_pauses(dut):
    assert await cycle(dut, rst_n=0) is None
    for address, word in enumerate([0xA53C, 0x8001, 0x0000, 0xFFFF]):
        await send_word(dut, word, address, pause=True)
    assert await cycle(dut, valid=0, data=1) is None


@cocotb.test()
async def test_abort_and_reset(dut):
    await cycle(dut, rst_n=0)
    await send_word(dut, 0x1234, 0)
    for _ in range(15):
        assert await cycle(dut, valid=1, data=1) is None
    assert await cycle(dut, rst_n=0, valid=1, data=1) is None
    await send_word(dut, 0xA55A, 0)

    for _ in range(15):
        assert await cycle(dut, valid=1, data=1) is None
    assert await cycle(dut, load=0, valid=1, data=1) is None
    await send_word(dut, 0x5AA5, 0)


@cocotb.test()
async def test_capacity_and_restart(dut):
    await cycle(dut, rst_n=0)
    for address in range(256):
        await send_word(dut, (address << 8) | (address ^ 0xFF), address)

    for _ in range(32):
        assert await cycle(dut, valid=1, data=1) is None

    await cycle(dut, load=0)
    await send_word(dut, 0xCAFE, 0)
