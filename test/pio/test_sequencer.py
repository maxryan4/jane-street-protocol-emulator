import cocotb
import cocotb.triggers


async def sequencer_cycle(dut, instruction=0, *, rst_n=1, start=0, tick=1):
    dut.clk.value = 0
    dut.rst_n.value = rst_n
    dut.start.value = start
    dut.tick.value = tick
    dut.instruction.value = instruction
    dut.sampled_bit.value = 0
    dut.serial_out_bit.value = 0
    dut.tx_empty.value = 1
    dut.rx_full.value = 0
    await cocotb.triggers.Timer(1, unit="ns")

    pin_command = int(dut.write_out.value), int(dut.write_oe.value), int(dut.write_pin.value), int(dut.write_value.value)
    fault = int(dut.fault.value)
    dut.clk.value = 1
    await cocotb.triggers.Timer(1, unit="ns")

    return int(dut.pc.value), pin_command, fault


@cocotb.test()
async def test_set_and_delay(dut):
    await sequencer_cycle(dut, rst_n=0)

    actual = await sequencer_cycle(dut, 0x1C19)
    expected = (1, (1, 0, 3, 1), 0)
    assert actual == expected, f"expected SET to write pin 3 high and advance, got {actual}"

    for tick in [0] + [1] * 7:
        actual = await sequencer_cycle(dut, 0x0079, tick=tick)
        expected = (1, (0, 0, 7, 1), 0)
        assert actual == expected, f"expected no write or advance during delay, got {actual}"

    actual = await sequencer_cycle(dut, 0x0079)
    expected = (2, (0, 1, 7, 1), 0)
    assert actual == expected, f"expected SET to enable pin 7 after seven ticks, got {actual}"


@cocotb.test()
async def test_jumps_and_restart(dut):
    await sequencer_cycle(dut, rst_n=0)

    for instruction, expected_pc in [(0x2080, 0), (0x0082, 1), (0x2041, 1), (0x2041, 1), (0x2041, 2), (0x200F, 15), (0x0000, 0)]:
        pc, _, fault = await sequencer_cycle(dut, instruction)
        assert pc == expected_pc, f"expected PC {expected_pc} after {instruction:#06x}, got {pc}"
        assert fault == int(instruction == 0x2080), f"unexpected fault signal for {instruction:#06x}: {fault}"

    await sequencer_cycle(dut, 0x1C82)
    pc, _, _ = await sequencer_cycle(dut, start=1)
    assert pc == 0, f"expected restart at slot 0, got {pc}"

    pc, _, fault = await sequencer_cycle(dut, 0x204F)
    assert (pc, fault) == (1, 0), f"expected restart to clear delay and X, got PC {pc}, fault {fault}"
