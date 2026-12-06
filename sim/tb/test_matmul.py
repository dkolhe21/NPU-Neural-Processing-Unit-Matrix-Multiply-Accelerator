# sim/tb/test_matmul.py
"""
Cocotb test for npu_top Wishbone register bridge.
Loads a 4x4 weight matrix, streams activations, asserts psum outputs
against Python golden model.
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge

BASE = 0x3000_0000


async def wb_write(dut, addr, data):
    """Single Wishbone write cycle."""
    await RisingEdge(dut.clk)
    dut.wbs_adr_i.value = addr
    dut.wbs_dat_i.value = data & 0xFFFFFFFF
    dut.wbs_we_i.value = 1
    dut.wbs_stb_i.value = 1
    dut.wbs_cyc_i.value = 1
    for _ in range(10):
        await RisingEdge(dut.clk)
        if dut.wbs_ack_o.value == 1:
            break
    dut.wbs_stb_i.value = 0
    dut.wbs_cyc_i.value = 0
    dut.wbs_we_i.value = 0
    await RisingEdge(dut.clk)


async def wb_read(dut, addr):
    """Single Wishbone read cycle. Returns int."""
    await RisingEdge(dut.clk)
    dut.wbs_adr_i.value = addr
    dut.wbs_we_i.value = 0
    dut.wbs_stb_i.value = 1
    dut.wbs_cyc_i.value = 1
    for _ in range(10):
        await RisingEdge(dut.clk)
        if dut.wbs_ack_o.value == 1:
            break
    val = int(dut.wbs_dat_o.value)
    dut.wbs_stb_i.value = 0
    dut.wbs_cyc_i.value = 0
    await RisingEdge(dut.clk)
    return val


@cocotb.test()
async def test_wb_matmul(dut):
    """Load weights, stream activations, check psums."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Reset
    dut.rst_n.value = 0
    dut.wbs_stb_i.value = 0
    dut.wbs_cyc_i.value = 0
    dut.wbs_we_i.value = 0
    dut.wbs_sel_i.value = 0xF
    dut.wbs_adr_i.value = 0
    dut.wbs_dat_i.value = 0
    for _ in range(5):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

    # ---- Golden model ----
    # Weight-stationary systolic: psums accumulate vertically through columns.
    # After pipeline fill (4 cycles), psum_out[i][j] = sum(A[k]*W[k][j] for k=0..i)
    # Bottom row (i=3) gives full dot product of activation vector with each weight column.
    W = [
        [1, 2, 3, 4],
        [5, 6, 7, 8],
        [2, 3, 1, 0],
        [4, 1, 2, 3],
    ]
    A = [10, 20, 30, 40]
    expected = [[sum(A[k] * W[k][j] for k in range(i + 1)) for j in range(4)] for i in range(4)]

    # ---- Phase 0: Load weights ----
    # Register map: weight PE[n] at 0x20 + n*4
    for i in range(4):
        for j in range(4):
            pe_idx = i * 4 + j
            addr = BASE | (0x20 + pe_idx * 4)
            await wb_write(dut, addr, W[i][j] & 0xFF)

    # ---- Phase 1: Load activations ----
    # Register map: in_a[n] at 0x08 + n*4
    for row in range(4):
        addr = BASE | (0x08 + row * 4)
        await wb_write(dut, addr, A[row] & 0xFF)

    # ---- Phase 2: Start ----
    await wb_write(dut, BASE | 0x00, 1)

    # ---- Phase 3: Poll done ----
    for _ in range(20):
        status = await wb_read(dut, BASE | 0x04)
        if status & 0x2:
            break
    assert status & 0x2, f"Accelerator did not finish, status={status:#x}"

    # ---- Phase 4: Read psums ----
    # Register map: psum[n] at 0x80 + n*4, row-major (n = i*4+j)
    for i in range(4):
        for j in range(4):
            flat = i * 4 + j
            addr = BASE | (0x80 + flat * 4)
            got = await wb_read(dut, addr)
            if got >= 0x80000000:
                got -= 0x100000000
            exp = expected[i][j]
            dut._log.info(f"psum[{i}][{j}] = {got}  (expected {exp})")
            assert got == exp, f"MISMATCH psum[{i}][{j}]: got {got}, expected {exp}"

    dut._log.info("ALL PSUMS MATCH — test passed.")
