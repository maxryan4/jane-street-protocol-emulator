# forwarding unit tests: every register combination
import cocotb
import cocotb.triggers


@cocotb.test()
async def test_every_register_combination(dut):
    dut.DIN.value, dut.RA_IN.value, dut.RB_IN.value = 0x1111, 0xAAAA, 0xBBBB
    for write in (0, 1):
        for dest in range(8):
            for a in range(8):
                for b in range(8):
                    dut.WEN.value, dut.AD.value = write, dest
                    dut.A.value, dut.B.value = a, b
                    await cocotb.triggers.Timer(1, unit="ns")
                    assert int(dut.RA_OUT.value) == (0x1111 if write and dest == a else 0xAAAA)
                    assert int(dut.RB_OUT.value) == (0x1111 if write and dest == b else 0xBBBB)
