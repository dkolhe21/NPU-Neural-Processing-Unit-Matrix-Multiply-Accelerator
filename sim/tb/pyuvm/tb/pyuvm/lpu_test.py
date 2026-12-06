"""
Tiny LPU pyuvm Tests
"""
import pyuvm
from pyuvm import *
from lpu_pkg import *
from lpu_env import *
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


class LpuBaseTest(uvm_test):
    """Base test with common setup"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.env = None
        self.vif = None

    def build_phase(self):
        # Get virtual interface
        self.vif = ConfigDB().get(self, "", "vif")
        if self.vif is None:
            raise RuntimeError("Virtual interface not found!")

        # Create environment
        self.env = LpuEnv("env", self)

    async def apply_reset(self):
        """Apply reset sequence"""
        self.vif.wbs_stb_i.value = 0
        self.vif.wbs_cyc_i.value = 0
        self.vif.wbs_we_i.value = 0
        self.vif.wbs_sel_i.value = 0
        self.vif.wbs_adr_i.value = 0
        self.vif.wbs_dat_i.value = 0

        self.vif.rst_n.value = 0
        for _ in range(10):
            await RisingEdge(self.vif.clk)

        self.vif.rst_n.value = 1
        for _ in range(5):
            await RisingEdge(self.vif.clk)

        self.logger.info("Reset complete")


@pyuvm.test()
class LpuSmokeTest(LpuBaseTest):
    """Smoke test with fixed pattern"""
    async def run_phase(self):
        self.raise_objection()
        await self.apply_reset()

        seq = LpuSmokeSeq("smoke_seq")
        await seq.start(self.env.wb_agent.sequencer)

        self.drop_objection()


@pyuvm.test()
class LpuRandomTest(LpuBaseTest):
    """Random test with multiple iterations"""
    async def run_phase(self):
        self.raise_objection()
        await self.apply_reset()

        seq = LpuRandomSeq("random_seq")
        seq.num_iterations = 20
        await seq.start(self.env.wb_agent.sequencer)

        self.drop_objection()


@pyuvm.test()
class LpuDirectedTest(LpuBaseTest):
    """Directed corner case tests"""
    async def run_phase(self):
        self.raise_objection()
        await self.apply_reset()

        seq = LpuDirectedSeq("directed_seq")
        await seq.start(self.env.wb_agent.sequencer)

        self.drop_objection()


@pyuvm.test()
class LpuPerfTest(LpuBaseTest):
    """Performance test"""
    async def run_phase(self):
        self.raise_objection()
        await self.apply_reset()

        seq = LpuRandomSeq("perf_seq")
        seq.num_iterations = 100
        import time
        start = time.time()
        await seq.start(self.env.wb_agent.sequencer)
        elapsed = time.time() - start

        cycles = int(elapsed * 100_000_000)  # 100MHz clock
        self.logger.info(f"Performance: 100 matmuls in ~{cycles} cycles ({cycles/100:.1f} cycles/matmul)")

        self.drop_objection()