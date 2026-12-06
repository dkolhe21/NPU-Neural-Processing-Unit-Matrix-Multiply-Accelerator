"""
Tiny LPU pyuvm Environment
"""
import pyuvm
from pyuvm import *
from lpu_pkg import *


class WbDriver(uvm_driver):
    """Wishbone driver"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.vif = None

    def build_phase(self):
        self.vif = ConfigDB().get(self, "", "vif")

    async def run_phase(self):
        while True:
            txn = await self.seq_item_port.get_next_item()
            await self.drive_txn(txn)
            self.seq_item_port.item_done()

    async def drive_txn(self, txn):
        await RisingEdge(self.vif.clk)
        self.vif.wbs_stb_i.value = 0
        self.vif.wbs_cyc_i.value = 0
        self.vif.wbs_we_i.value = 0
        self.vif.wbs_sel_i.value = 0
        self.vif.wbs_adr_i.value = 0
        self.vif.wbs_dat_i.value = 0

        if txn.txn_type == "WRITE":
            await RisingEdge(self.vif.clk)
            self.vif.wbs_stb_i.value = 1
            self.vif.wbs_cyc_i.value = 1
            self.vif.wbs_we_i.value = 1
            self.vif.wbs_sel_i.value = txn.sel
            self.vif.wbs_adr_i.value = (0x3000_0000 | txn.addr)
            self.vif.wbs_dat_i.value = txn.data

            # Wait for ACK
            while self.vif.wbs_ack_o.value != 1:
                await RisingEdge(self.vif.clk)

            await RisingEdge(self.vif.clk)
            self.vif.wbs_stb_i.value = 0
            self.vif.wbs_cyc_i.value = 0
            self.vif.wbs_we_i.value = 0
            self.vif.wbs_sel_i.value = 0

        elif txn.txn_type == "READ":
            await RisingEdge(self.vif.clk)
            self.vif.wbs_stb_i.value = 1
            self.vif.wbs_cyc_i.value = 1
            self.vif.wbs_we_i.value = 0
            self.vif.wbs_sel_i.value = txn.sel
            self.vif.wbs_adr_i.value = (0x3000_0000 | txn.addr)

            # Wait for ACK
            while self.vif.wbs_ack_o.value != 1:
                await RisingEdge(self.vif.clk)

            txn.rdata = int(self.vif.wbs_dat_o.value)
            txn.ack = int(self.vif.wbs_ack_o.value)

            await RisingEdge(self.vif.clk)
            self.vif.wbs_stb_i.value = 0
            self.vif.wbs_cyc_i.value = 0
            self.vif.wbs_sel_i.value = 0


class WbMonitor(uvm_monitor):
    """Wishbone monitor"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.vif = None
        self.ap = uvm_analysis_port("ap", self)

    def build_phase(self):
        self.vif = ConfigDB().get(self, "", "vif")

    async def run_phase(self):
        while True:
            await RisingEdge(self.vif.clk)
            if self.vif.wbs_stb_i.value == 1 and self.vif.wbs_cyc_i.value == 1:
                txn = WbTxn("wb_mon_txn")
                txn.addr = int(self.vif.wbs_adr_i.value) & 0xFF
                txn.data = int(self.vif.wbs_dat_i.value)
                txn.sel = int(self.vif.wbs_sel_i.value)
                txn.txn_type = "WRITE" if int(self.vif.wbs_we_i.value) else "READ"

                # Wait for ACK
                while self.vif.wbs_ack_o.value != 1:
                    await RisingEdge(self.vif.clk)

                txn.rdata = int(self.vif.wbs_dat_o.value)
                txn.ack = int(self.vif.wbs_ack_o.value)
                self.ap.write(txn)


class WbAgent(uvm_agent):
    """Wishbone agent"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.driver = None
        self.monitor = None
        self.sequencer = None

    def build_phase(self):
        self.driver = WbDriver("driver", self)
        self.monitor = WbMonitor("monitor", self)
        self.sequencer = uvm_sequencer("sequencer", self)

    def connect_phase(self):
        self.driver.seq_item_port.connect(self.sequencer.seq_item_export)


class LpuScoreboard(uvm_scoreboard):
    """Scoreboard with golden model comparison"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.expected_txn = None
        self.has_expected = False

    def write_expected(self, txn):
        """Called by sequence when launching a test"""
        self.expected_txn = txn
        self.has_expected = True
        self.logger.info(f"Expected matmul set: golden={txn.golden}")

    def write(self, txn):
        """Called by monitor for each WB transaction"""
        if txn.txn_type == "READ" and 0x80 <= txn.addr <= 0xBC:
            idx = (txn.addr - 0x80) >> 2
            if self.has_expected:
                exp = self.expected_txn.golden[idx]
                got = txn.rdata if txn.rdata < 0x80000000 else txn.rdata - 0x100000000
                if got != exp:
                    self.logger.error(f"MISMATCH psum[{idx}] @ addr=0x{txn.addr:02x}: got={got} expected={exp}")
                    raise AssertionError(f"MISMATCH psum[{idx}]")
                else:
                    self.logger.info(f"MATCH psum[{idx}] @ addr=0x{txn.addr:02x}: {got}")


class LpuCoverage(uvm_subscriber):
    """Functional coverage collector"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.wb_write_count = 0
        self.wb_read_count = 0
        self.addr_counts = {}

    def write(self, txn):
        if txn.txn_type == "WRITE":
            self.wb_write_count += 1
        elif txn.txn_type == "READ":
            self.wb_read_count += 1

        self.addr_counts[txn.addr] = self.addr_counts.get(txn.addr, 0) + 1

    def report_phase(self):
        self.logger.info("=== COVERAGE REPORT ===")
        self.logger.info(f"WB Write: {self.wb_write_count}")
        self.logger.info(f"WB Read:  {self.wb_read_count}")
        for addr, count in sorted(self.addr_counts.items()):
            self.logger.info(f"  Addr 0x{addr:02x}: {count}")
        self.logger.info("========================")


class LpuEnv(uvm_env):
    """Top-level verification environment"""
    def __init__(self, name, parent):
        super().__init__(name, parent)
        self.wb_agent = None
        self.scoreboard = None
        self.coverage = None

    def build_phase(self):
        # Config
        cfg = LpuCfg("cfg")
        ConfigDB().set(self, "*", "cfg", cfg)

        # Components
        self.wb_agent = WbAgent("wb_agent", self)
        self.scoreboard = LpuScoreboard("scoreboard", self)
        self.coverage = LpuCoverage("coverage", self)

    def connect_phase(self):
        self.wb_agent.monitor.ap.connect(self.scoreboard.analysis_export)
        self.wb_agent.monitor.ap.connect(self.coverage.analysis_export)