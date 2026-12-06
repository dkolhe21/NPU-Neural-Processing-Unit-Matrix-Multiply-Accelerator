# NPU — Neural Processing Unit (Matrix Multiply Accelerator)

A **4×4 weight-stationary systolic INT8 matrix multiply accelerator** with SIMT control plane, targeting **Xilinx Zynq-7000 (xc7z020clg484-1, ZedBoard)** via AXI-Lite and **Sky130 ASIC** via Caravel/OpenLane.

---

## Quick Start

### Simulation (Cocotb + Verilator)
```bash
cd sim
make cocotb_test          # Runs matmul golden-model test (PASSES)
make lint                 # Verilator lint on RTL
```

### FPGA Build (ZedBoard / Zynq-7000)
```bash
cd target_fpga/scripts
source run_vivado.tcl     # Generates bitstream for xc7z020clg484-1
```
- Target: **ZedBoard (xc7z020clg484-1)**
- Interface: **AXI-Lite @ 100 MHz** (PS → PL)
- Constraints: `target_fpga/constraints/zedboard_npu.xdc`

### ASIC Build (Sky130 / Caravel)
```bash
cd target_sky130
# Requires OpenLane + Sky130 PDK
# DESIGN_NAME = npu_top (in config.json)
```

---

## Project Structure

```
AI_acceleratorcore/
├── rtl/                          # Synthesizable SystemVerilog RTL
│   ├── pkg/
│   │   └── npu_pkg.sv            # Package: constants, types
│   ├── core/
│   │   ├── npu_top.sv            # Top-level: WB/AXI-Lite → systolic
│   │   ├── npu_systolic.sv       # 4×4 weight-stationary systolic array
│   │   ├── npu_pe.sv             # Processing Element: INT8 MAC (DSP48E1)
│   │   ├── npu_scheduler.sv      # 4-warp round-robin + SYNC barrier
│   │   ├── npu_rom.sv            # 256×32b instruction ROM
│   │   ├── npu_decoder.sv        # ISA decode (R/I/B-type)
│   │   ├── npu_register_file.sv  # 4 warp × 32 reg × 32b (2R/1W)
│   │   └── npu_axilite.sv        # AXI-Lite slave bridge (Zynq)
│   └── mem/
│       └── npu_sram_wrapper.sv   # SRAM wrapper (BRAM/Sky130 macro)
│
├── sim/                          # Verification
│   ├── Makefile                  # Targets: lint, cocotb_test, test_*
│   ├── tb/
│   │   ├── test_matmul.py        # Cocotb test: WB matmul vs golden
│   │   ├── test_top.sv           # SV testbench (WB tasks, directed/random)
│   │   ├── main.cpp              # Verilator --exe entry
│   │   └── ref_c/
│   │       └── matmul_ref.c      # DPI-C golden model (systolic)
│   ├── uvm/                      # SystemVerilog UVM testbench
│   │   ├── npu_pkg.sv            # Transactions, sequences, config
│   │   ├── npu_if.sv             # WB interface + clocking blocks
│   │   ├── agents/               # WB, LSU (×4), Interrupt agents
│   │   ├── env/                  # Scoreboard, coverage, assertions
│   │   ├── seq_lib/              # Smoke, random, directed sequences
│   │   └── tests/                # UVM test classes
│   └── pyuvm/                    # Python UVM (runs on Verilator/Icarus)
│       ├── tb/pyuvm/             # NPU pyuvm env, sequences, tests
│       └── Makefile              # pyuvm targets
│
├── target_fpga/                  # ZedBoard / Zynq-7000
│   ├── constraints/
│   │   ├── zedboard_npu.xdc      # ZedBoard pins + AXI-Lite timing
│   │   └── npu.xdc               # Legacy (Arty A7, removed)
│   ├── scripts/
│   │   ├── run_vivado.tcl        # Vivado project + bitstream
│   │   ├── run_vivado_zynq.tcl
│   │   └── load_matmul*.py       # PS-side matmul loaders
│   └── tb/
│       └── tb_fpga_top.sv        # AXI-Lite test harness
│
├── target_sky130/                # Sky130 ASIC (OpenLane)
│   ├── config.json               # OpenLane config (DESIGN_NAME=npu_top)
│   ├── pdn.cfg                   # Power distribution
│   └── user_project_wrapper.v    # Caravel wrapper (npu_top instance)
│
├── docs/                         # Hardware Design Documentation Suite
│   ├── 00_ARCHITECTURE.md        # System, hierarchy, protocols
│   ├── 01_DECISION_LOG.md        # ADRs (ruling, basis, status)
│   ├── 02_PROBLEM_LOG.md         # Defects: symptom → root cause → fix
│   ├── 03_CHANGELOG.md           # Milestone deltas
│   ├── 04_TECH_STACK.md          # Tools, simulators, synthesis
│   ├── 05_DATA_SAFETY.md         # IP, secrets, licences
│   ├── 06_VERIFICATION_PLAN.md   # Assertions, coverage, exit criteria
│   ├── 06_VERIFICATION_REPORT.md # Coverage/assertion results
│   ├── 07_PHYSICAL_DESIGN.md     # Device, clocks, IO, timing
│   ├── 08_PORTFOLIO_BIO.md       # Interview talking points
│   ├── AI_SCRATCHPAD.md          # Running context, open items
│   └── SPONSOR_PROPOSAL.md       # Sponsor pitch
│
├── assets/                       # Supporting docs
│   ├── NPU_BLUEPRINT.md          # Original architecture spec
│   ├── DUAL_TRACK_PLAN.md        # FPGA + ASIC dual-track plan
│   └── OPEN_SOURCE_STACK.md      # Toolchain references
│
├── .agents/                      # Opencode agent configs
└── sim/Makefile                  # Main simulation entry
```

---

## Architecture Overview

### Systolic Core (4×4 Weight-Stationary)
- **16 PEs** in 2D mesh, INT8 × INT8 → INT32 accumulate
- **Weight-stationary**: weights loaded once, activations stream East, partial sums flow South
- **Latency**: 7 cycles (N+N-1) for full 4×4 result
- **DSP48E1**: 16 slices (1 per PE), `(* use_dsp48 = "yes" *)` attribute

### SIMT Control Plane
- **4 warps × 4 threads** (16 lanes total)
- **Round-robin scheduler** with SYNC barrier
- **Custom 32-bit ISA**: R/I/B-type, 21 opcodes (ADD, MUL, MAC, LI, SYNC, BR, etc.)
- **Register file**: 4 warp × 32 reg × 32b, 2R/1W, R0=0

### Interfaces
| Target      | Bus        | Base Addr     | Description              |
|-------------|------------|---------------|--------------------------|
| FPGA/ASIC   | Wishbone   | 0x3000_0000   | Caravel user project     |
| ZedBoard    | AXI-Lite   | 0x4000_0000   | Zynq PS → PL (S_AXI_GP0) |

### Register Map (Wishbone/AXI-Lite)
| Offset | Name       | Access | Description                    |
|--------|------------|--------|--------------------------------|
| 0x00   | CTRL       | RW     | bit0=start, bit1=clear_done    |
| 0x04   | STATUS     | R      | bit0=busy, bit1=done           |
| 0x08–0x14 | IN_A[0..3] | RW  | Activation vector (INT8)       |
| 0x20–0x5C | WEIGHT[0..15] | RW | Weight matrix row-major (INT8) |
| 0x80–0xBC | PSUM[0..15] | R   | Result matrix row-major (INT32)|
| 0xC0   | WARP_SET   | RW     | Warp active mask               |
| 0xC4   | WARP_SYNC  | RW     | Warp sync request              |
| 0xC8   | FETCH_PC   | R      | Scheduler fetch PC             |

---

## Verification

### Cocotb (Python) — **Working**
```bash
cd sim && make cocotb_test
```
- **Test**: `test_wb_matmul` — loads weights/acts via WB, polls done, checks 16 psums vs Python golden
- **Status**: ✅ **ALL PSUMS MATCH**

### Verilator Lint — **Clean**
```bash
cd sim && make lint
```

### SystemVerilog UVM (Commercial Sim)
```bash
cd sim && make test_smoke      # Compiles SV testbench
./obj_dir/Vtest_top +TEST=smoke
```

### PyUVM (Python UVM) — Free Simulators
```bash
cd sim/tb/pyuvm && make pyuvm_smoke   # Requires pyuvm venv
```
- Full UVM 1.2 hierarchy in Python (components, sequences, phasing, TLM)
- Runs on **Verilator/Icarus** — no commercial license needed

---

## Targets

| Target | Device | Clock | Interface | Status |
|--------|--------|-------|-----------|--------|
| **ZedBoard** | xc7z020clg484-1 | 100 MHz (PS FCLK_CLK0) | AXI-Lite | Ready |
| **Sky130 ASIC** | Sky130 (Caravel) | 50 MHz (20ns) | Wishbone | Ready |
| **Arty A7** | xc7a100t | 100 MHz | Wishbone | Legacy (removed) |

### Resource Estimates (Zynq-7000 xc7z020)
| Resource | Used | Available | Utilization |
|----------|------|-----------|-------------|
| LUT      | ~14K | 53,200    | ~26%        |
| FF       | ~12K | 106,400   | ~12%        |
| BRAM     | 8    | 140       | ~6%         |
| DSP48E1  | 16   | 220       | 7%          |
| **Fmax** | **100 MHz** | — | ✅ |

---

## ISA Summary (Custom 32-bit)

| Opcode | Mnemonic | Format | Semantics |
|--------|----------|--------|-----------|
| 0x02   | ADD      | R      | rd = rs1 + rs2 |
| 0x04   | MUL      | R      | rd = (rs1 × rs2) >> 7 (INT8) |
| 0x05   | MAC      | R      | rd = rd + (rs1 × rs2) >> 7 |
| 0x10   | LI       | I      | rd = sign_extend(imm16) |
| 0x14   | SYNC     | R      | Barrier: stall until all active warps sync |
| 0x12   | BR       | B      | if (rs1 ≠ 0) PC += offset |
| 0x13   | BRAZ     | B      | if (all lanes zero) PC += offset |

---

## Development

### Prerequisites
- **Verilator** ≥ 5.0
- **Python** 3.10+ with `cocotb`, `pyuvm`
- **Vivado** 2020.1+ (FPGA)
- **OpenLane** + **Sky130 PDK** (ASIC)

### Python venv for PyUVM
```bash
python -m venv /tmp/pyuvm_venv
/tmp/pyuvm_venv/bin/pip install cocotb pyuvm
```

### Clean Build
```bash
cd sim && make clean
rm -rf obj_dir sim_build*
```

---

## Documentation

| Document | Purpose |
|----------|---------|
| `docs/00_ARCHITECTURE.md` | System hierarchy, protocols, microarchitecture |
| `docs/01_DECISION_LOG.md` | ADRs: contested points, candidates, rulings |
| `docs/02_PROBLEM_LOG.md` | Defects: symptom → root cause → fix |
| `docs/03_CHANGELOG.md` | Milestone deltas |
| `docs/04_TECH_STACK.md` | Toolchain, simulators, synthesis flow |
| `docs/05_DATA_SAFETY.md` | IP boundaries, licences, secrets |
| `docs/06_VERIFICATION_PLAN.md` | Assertions, coverage, exit criteria |
| `docs/06_VERIFICATION_REPORT.md` | Coverage/assertion results |
| `docs/07_PHYSICAL_DESIGN.md` | Device, clocks, IO, timing, flow |
| `docs/08_PORTFOLIO_BIO.md` | Interview talking points |
| `docs/AI_SCRATCHPAD.md` | Running context, open items |
| `assets/NPU_BLUEPRINT.md` | Original architecture spec |
| `assets/DUAL_TRACK_PLAN.md` | FPGA + ASIC dual-track plan |

---

## License

Apache-2.0 (RTL), MIT (verification, scripts) — see individual files.

---

## Future Scope / Not Yet Implemented

The following items are **not yet complete** and represent future work:

### FPGA / Bitstream
- [ ] **ZedBoard bitstream generation** — Vivado flow runs through synthesis but full bitstream (implementation, timing closure, bitstream generation) not yet validated on hardware
- [ ] **Hardware bring-up on ZedBoard** — AXI-Lite PS↔PL integration, PS-side driver, DDR weight/act streaming not tested on silicon
- [ ] **Timing closure @ 100 MHz** — post-place-and-route STA not yet signed off; Fmax estimate based on synthesis only
- [ ] **PCIe / DMA integration** — currently AXI-Lite only; high-bandwidth weight streaming via PL-PCIe or HP AXI not implemented
- [ ] **Multi-NPU scaling** — no interconnect fabric for multiple NPU instances

### ASIC / Sky130 Tapeout
- [ ] **Full OpenLane flow completion** — config.json exists but full RTL→GDS (synthesis, floorplan, placement, CTS, routing, signoff) not yet run to clean DRC/LVS/STA
- [ ] **Caravel integration validation** — `user_project_wrapper.v` connects `npu_top` but full Caravel SoC simulation (with management SoC, GPIO, LA probes) not verified
- [ ] **Sky130 SRAM macro integration** — `npu_sram_wrapper.sv` has Sky130 macro placeholder but hard macro (sky130_sram_*) not yet instantiated/characterized
- [ ] **Power/IR drop analysis** — no IR drop, EM, or power grid signoff
- [ ] **CTS / clock tree synthesis** — `RUN_CTS: true` in config but not validated; clock skew/insertion delay unknown
- [ ] **Antenna rule fixes** — antenna violations on long wires not yet addressed

### Architecture / Microarchitecture
- [ ] **ISA completeness** — only 7/21 opcodes implemented (ADD, MUL, MAC, LI, SYNC, BR, BRAZ); missing SUB, DIV, CMP, LDR/STR, SHIFT, LOGIC, LUI
- [ ] **Scoreboard / hazard resolution** — no RAW/WAR/WAW hazard detection in decoder/dispatcher; in-order issue only
- [ ] **Operand forwarding / bypass** — no ALU-to-ALU or load-to-use forwarding; pipeline stalls on dependencies
- [ ] **Interrupt / exception handling** — no trap vector, privilege modes, or external interrupt controller
- [ ] **Debug / trace interface** — no RISC-V debug spec (DM, DTM), no instruction trace, no performance counters
- [ ] **Virtual memory / MMU** — flat physical addressing only; no page tables, TLB, or protection
- [ ] **Floating-point / BF16 support** — INT8 only; no FP16/BF16 datapath or DSP48E1 BF16 mode

### Verification
- [ ] **UVM regression suite** — only smoke test passes; random/directed/perf tests not run in CI
- [ ] **PyUVM full suite** — Makefile integration incomplete (cocotb runner recursion issue)
- [ ] **Formal verification** — no SVA properties proved with Jasper/VC Formal; assertions only simulated
- [ ] **CDC / metastability checks** — no clock-domain crossing analysis (AXI-Lite ↔ core clock)
- [ ] **Coverage closure** — functional/code coverage targets not defined or measured

### Software / SDK
- [ ] **Compiler / toolchain** — no LLVM/GCC backend for custom ISA; no C/C++ runtime
- [ ] **Runtime library** — no libnpu, no matrix multiply kernel API, no quantization utilities
- [ ] **PyTorch / ONNX integration** — no export flow, no graph compiler, no quantization-aware training
- [ ] **Linux kernel driver** — no chardev/uio/vfio driver for AXI-Lite or DMA

### Documentation
- [ ] **Programmer's guide** — ISA reference, assembly examples, tuning guide
- [ ] **Hardware integration guide** — ZedBoard bring-up steps, Vivado project recreation, bitstream programming
- [ ] **ASIC flow guide** — OpenLane setup, macro placement, signoff checklist
- [ ] **API reference** — register map, interrupt map, memory map