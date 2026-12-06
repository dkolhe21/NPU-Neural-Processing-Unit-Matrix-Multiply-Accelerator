"""
Tiny LPU pyuvm Package
Python implementation of UVM components for lpu verification.
"""
import pyuvm
from pyuvm import *
import cocotb
from cocotb.triggers import RisingEdge, Timer
from cocotb.clock import Clock
import random


# Transaction classes
class WbTxn(uvm_sequence_item):
    """Wishbone transaction"""
    def __init__(self, name="wb_txn"):
        super().__init__(name)
        self.txn_type = "WRITE"  # WRITE, READ, RESET
        self.addr = 0
        self.data = 0
        self.sel = 0xF
        self.rdata = 0
        self.ack = 0

    def __str__(self):
        return f"WB_TXN: type={self.txn_type} addr=0x{self.addr:02x} data=0x{self.data:08x} rdata=0x{self.rdata:08x} ack={self.ack}"


class MatmulTxn(uvm_sequence_item):
    """Matrix multiply golden transaction"""
    def __init__(self, name="matmul_txn"):
        super().__init__(name)
        self.weight = [0] * 16
        self.act = [0] * 4
        self.psum = [0] * 16
        self.golden = [0] * 16

    def compute_golden(self):
        """Compute golden results for weight-stationary systolic array"""
        for i in range(4):
            for j in range(4):
                idx = i * 4 + j
                acc = 0
                for k in range(i + 1):
                    acc += self.act[k] * self.weight[k * 4 + j]
                self.golden[idx] = acc

    def __str__(self):
        return f"MATMUL_TXN: W={self.weight} A={self.act} Golden={self.golden}"


# Configuration
class LpuCfg(uvm_object):
    def __init__(self, name="lpu_cfg"):
        super().__init__(name)
        self.enable_coverage = True
        self.enable_assertions = True
        self.max_latency_cycles = 1000
        self.num_warps = 4
        self.num_banks = 4


# Base sequence with common tasks
class LpuBaseSeq(uvm_sequence):
    def __init__(self, name="lpu_base_seq"):
        super().__init__(name)
        self.cfg = None

    async def pre_body(self):
        self.cfg = ConfigDB().get(None, "", "cfg")
        if self.cfg is None:
            self.cfg = LpuCfg("cfg")
            ConfigDB().set(None, "*", "cfg", self.cfg)

    async def wb_write(self, addr, data):
        """Single Wishbone write"""
        txn = WbTxn("wb_write")
        txn.txn_type = "WRITE"
        txn.addr = addr
        txn.data = data & 0xFFFFFFFF
        txn.sel = 0xF
        await self.start_item(txn)
        await self.finish_item(txn)

    async def wb_read(self, addr):
        """Single Wishbone read"""
        txn = WbTxn("wb_read")
        txn.txn_type = "READ"
        txn.addr = addr
        txn.sel = 0xF
        await self.start_item(txn)
        await self.finish_item(txn)
        return txn.rdata

    async def poll_done(self, max_cycles=1000):
        """Poll status until done bit set"""
        for _ in range(max_cycles):
            status = await self.wb_read(0x04)
            if status & 0x2:
                return
        raise AssertionError("Timeout waiting for done bit")

    async def load_weights(self, weights):
        """Load 16 weight values"""
        for i, w in enumerate(weights):
            addr = 0x20 + i * 4
            await self.wb_write(addr, w & 0xFF)

    async def load_acts(self, acts):
        """Load 4 activation values"""
        for i, a in enumerate(acts):
            addr = 0x08 + i * 4
            await self.wb_write(addr, a & 0xFF)

    async def start_accel(self):
        await self.wb_write(0x00, 0x1)

    async def clear_done(self):
        await self.wb_write(0x00, 0x2)

    async def read_psums(self):
        """Read all 16 psums"""
        psums = []
        for i in range(16):
            addr = 0x80 + i * 4
            data = await self.wb_read(addr)
            psums.append(data if data < 0x80000000 else data - 0x100000000)
        return psums


# Smoke test sequence
class LpuSmokeSeq(LpuBaseSeq):
    async def body(self):
        # Fixed pattern from original test
        weight = [1, 2, 3, 4, 5, 6, 7, 8, 2, 3, 1, 0, 4, 1, 2, 3]
        act = [10, 20, 30, 40]

        # Compute golden
        golden = [0] * 16
        for i in range(4):
            for j in range(4):
                idx = i * 4 + j
                acc = 0
                for k in range(i + 1):
                    acc += act[k] * weight[k * 4 + j]
                golden[idx] = acc

        self.logger.info(f"Starting smoke test: W={weight} A={act}")
        await self.load_weights(weight)
        await self.load_acts(act)
        await self.start_accel()
        await self.poll_done()
        psums = await self.read_psums()

        self.logger.info(f"Got psums={psums}")
        self.logger.info(f"Expected golden={golden}")

        for i in range(16):
            if psums[i] != golden[i]:
                self.logger.error(f"MISMATCH psum[{i}]: got={psums[i]} expected={golden[i]}")
                raise AssertionError(f"MISMATCH psum[{i}]")
            else:
                self.logger.info(f"MATCH psum[{i}]: {psums[i]}")

        self.logger.info("Smoke test completed")


# Random test sequence
class LpuRandomSeq(LpuBaseSeq):
    def __init__(self, name="lpu_random_seq"):
        super().__init__(name)
        self.num_iterations = 20

    async def body(self):
        for iter in range(self.num_iterations):
            weight = [random.randint(-128, 127) for _ in range(16)]
            act = [random.randint(-128, 127) for _ in range(4)]

            golden = [0] * 16
            for i in range(4):
                for j in range(4):
                    idx = i * 4 + j
                    acc = 0
                    for k in range(i + 1):
                        acc += act[k] * weight[k * 4 + j]
                    golden[idx] = acc

            self.logger.info(f"Iteration {iter+1}/{self.num_iterations}")
            await self.load_weights(weight)
            await self.load_acts(act)
            await self.start_accel()
            await self.poll_done()
            psums = await self.read_psums()

            for i in range(16):
                if psums[i] != golden[i]:
                    self.logger.error(f"MISMATCH psum[{i}]: got={psums[i]} expected={golden[i]}")
                    raise AssertionError(f"MISMATCH psum[{i}]")

            await self.clear_done()

        self.logger.info(f"Completed {self.num_iterations} random iterations")


# Directed test sequence
class LpuDirectedSeq(LpuBaseSeq):
    def __init__(self, name="lpu_directed_seq"):
        super().__init__(name)

    async def body(self):
        test_cases = [
            ("ZERO_WEIGHTS", [0]*16, [random.randint(-128, 127) for _ in range(4)]),
            ("MAX_WEIGHTS", [127]*16, [127]*4),
            ("NEG_WEIGHTS", [-128]*16, [127]*4),
            ("ZERO_ACTS", [random.randint(-128, 127) for _ in range(16)], [0]*4),
            ("ALT_SIGNS", [100 if i%2==0 else -100 for i in range(16)], [50 if i%2==0 else -50 for i in range(4)]),
            ("BOUNDARY", [127]*4 + [-128]*4 + [1]*4 + [-1]*4, [127, -128, 1, -1]),
        ]

        for name, weight, act in test_cases:
            golden = [0] * 16
            for i in range(4):
                for j in range(4):
                    idx = i * 4 + j
                    acc = 0
                    for k in range(i + 1):
                        acc += act[k] * weight[k * 4 + j]
                    golden[idx] = acc

            self.logger.info(f"Running directed test: {name}")
            await self.load_weights(weight)
            await self.load_acts(act)
            await self.start_accel()
            await self.poll_done()
            psums = await self.read_psums()

            for i in range(16):
                if psums[i] != golden[i]:
                    self.logger.error(f"MISMATCH {name} psum[{i}]: got={psums[i]} expected={golden[i]}")
                    raise AssertionError(f"MISMATCH {name} psum[{i}]")

            await self.clear_done()

        self.logger.info("Directed test suite completed")