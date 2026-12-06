# pyuvm Makefile for cocotb tests
SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# Core RTL
VERILOG_SOURCES += $(PWD)/../rtl/pkg/lpu_pkg.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_pe.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_systolic.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_scheduler.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_rom.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_decoder.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_register_file.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_top.sv
VERILOG_SOURCES += $(PWD)/../rtl/core/lpu_axilite.sv

TOPLEVEL = lpu_top

# Verilator options
EXTRA_ARGS += -I$(PWD)/../rtl/core
EXTRA_ARGS += --sv
EXTRA_ARGS += --trace
EXTRA_ARGS += --trace-structs

# Python path for pyuvm modules
export PYTHONPATH := $(PWD):$(PYTHONPATH)

# Test targets
pyuvm_smoke:
	$(MAKE) SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) MODULE=tb.pyuvm.lpu_test \
		VERILOG_SOURCES="$(VERILOG_SOURCES)" \
		COCOTB_TEST_MODULES=tb.pyuvm.lpu_test \
		COCOTB_TESTCASE=LpuSmokeTest

pyuvm_random:
	$(MAKE) SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) MODULE=tb.pyuvm.lpu_test \
		VERILOG_SOURCES="$(VERILOG_SOURCES)" \
		COCOTB_TEST_MODULES=tb.pyuvm.lpu_test \
		COCOTB_TESTCASE=LpuRandomTest

pyuvm_directed:
	$(MAKE) SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) MODULE=tb.pyuvm.lpu_test \
		VERILOG_SOURCES="$(VERILOG_SOURCES)" \
		COCOTB_TEST_MODULES=tb.pyuvm.lpu_test \
		COCOTB_TESTCASE=LpuDirectedTest

pyuvm_perf:
	$(MAKE) SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) MODULE=tb.pyuvm.lpu_test \
		VERILOG_SOURCES="$(VERILOG_SOURCES)" \
		COCOTB_TEST_MODULES=tb.pyuvm.lpu_test \
		COCOTB_TESTCASE=LpuPerfTest

# Include cocotb's makefile
include $(shell /tmp/pyuvm_venv/bin/cocotb-config --makefiles)/Makefile.sim