# sim/Makefile
SIM ?= verilator
TOPLEVEL_LANG ?= systemverilog

# Core RTL
RTL_SOURCES += $(PWD)/../rtl/pkg/npu_pkg.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_pe.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_systolic.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_scheduler.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_rom.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_decoder.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_register_file.sv
RTL_SOURCES += $(PWD)/../rtl/core/npu_top.sv

# AXI-Lite wrapper (Zynq-7000 target)
RTL_SOURCES += $(PWD)/../rtl/core/npu_axilite.sv

# Cocotb testbench sources (original Python-based test)
COCOTB_SOURCES = $(RTL_SOURCES)
COCOTB_SOURCES += $(PWD)/tb/test_matmul.py

# SystemVerilog testbench sources (new UVM-style testbench)
# Note: Agent classes (wb_agent, lsu_agent, int_agent), UVM env, and sequence classes 
# are for commercial simulators with full UVM support.
# For Verilator compatibility, test_top.sv uses inline tasks and functions.
SV_TB_SOURCES = $(RTL_SOURCES)
SV_TB_SOURCES += $(PWD)/tb/uvm/npu_if.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/npu_pkg.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/agents/npu_lsu_if.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/agents/npu_int_if.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/env/npu_assertions.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/env/npu_scheduler_assertions.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/env/npu_systolic_assertions.sv
SV_TB_SOURCES += $(PWD)/tb/uvm/env/npu_assertions_bind.sv
SV_TB_SOURCES += $(PWD)/tb/test_top.sv
SV_TB_SOURCES += $(PWD)/tb/main.cpp

# DPI-C reference model
SV_TB_SOURCES += $(PWD)/tb/ref_c/matmul_ref.c

# Verilator needs to know where to find includes
EXTRA_ARGS += -I$(PWD)/../rtl/core
EXTRA_ARGS += -I$(PWD)/tb/uvm
EXTRA_ARGS += --sv
EXTRA_ARGS += --assert
EXTRA_ARGS += --coverage
EXTRA_ARGS += --trace
EXTRA_ARGS += --trace-structs
EXTRA_ARGS += --timing

# DPI-C compile flags
EXTRA_ARGS += -CFLAGS "-I$(PWD)/tb/ref_c"
EXTRA_ARGS += -LDFLAGS "-L$(PWD)/tb/ref_c"

# Build directory (Verilator uses obj_dir by default)
BUILD_DIR = obj_dir

# Lint-only target (for RTL only)
lint:
	verilator --lint-only -Wall $(EXTRA_ARGS) $(RTL_SOURCES) --top-module npu_top 2>&1 | grep -v "lint_off" || true

# AXI-Lite wrapper lint
lint_axilite:
	verilator --lint-only -Wall $(EXTRA_ARGS) $(RTL_SOURCES) --top-module npu_axilite 2>&1 | grep -v "lint_off" || true

# Lint SystemVerilog testbench
lint_sv_tb:
	verilator --lint-only -Wall $(EXTRA_ARGS) $(SV_TB_SOURCES) --top-module test_top 2>&1 | grep -v "lint_off" || true

# Compile SystemVerilog testbench with Verilator
# Use -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND -Wno-WIDTHEXPAND to suppress width warnings
$(BUILD_DIR)/Vtest_top: $(SV_TB_SOURCES)
	verilator $(EXTRA_ARGS) -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND -Wno-WIDTHEXPAND \
		--cc --exe --build -j 0 \
		--top-module test_top \
		-o Vtest_top \
		$(SV_TB_SOURCES)

# Test targets for SystemVerilog testbench (run compiled binary with plusargs)
test_smoke: $(BUILD_DIR)/Vtest_top
	./$(BUILD_DIR)/Vtest_top +TEST=smoke

test_random: $(BUILD_DIR)/Vtest_top
	./$(BUILD_DIR)/Vtest_top +TEST=random

test_directed: $(BUILD_DIR)/Vtest_top
	./$(BUILD_DIR)/Vtest_top +TEST=directed

test_perf: $(BUILD_DIR)/Vtest_top
	./$(BUILD_DIR)/Vtest_top +TEST=perf

# Original cocotb test target (kept for compatibility)
cocotb_test:
	$(MAKE) SIM=verilator TOPLEVEL=npu_top MODULE=tb.test_matmul VERILOG_SOURCES="$(COCOTB_SOURCES)"

# pyuvm test targets (using dedicated Makefile)
pyuvm_smoke:
	$(MAKE) -C $(PWD)/tb/pyuvm pyuvm_smoke

pyuvm_random:
	$(MAKE) -C $(PWD)/tb/pyuvm pyuvm_random

pyuvm_directed:
	$(MAKE) -C $(PWD)/tb/pyuvm pyuvm_directed

pyuvm_perf:
	$(MAKE) -C $(PWD)/tb/pyuvm pyuvm_perf

# Run all pyuvm tests
pyuvm_all: pyuvm_smoke pyuvm_random pyuvm_directed

# Compile reference model
ref_model:
	gcc -shared -fPIC -o $(PWD)/tb/ref_c/libmatmul_ref.so $(PWD)/tb/ref_c/matmul_ref.c

# Run all SystemVerilog tests
test_all: test_smoke test_random test_directed

# Clean
clean:
	rm -rf $(BUILD_DIR) *.log *.vcd sim_build_*

.PHONY: lint lint_axilite lint_sv_tb test_smoke test_random test_directed test_perf cocotb_test ref_model test_all clean pyuvm_smoke pyuvm_random pyuvm_directed pyuvm_perf pyuvm_waves pyuvm_all