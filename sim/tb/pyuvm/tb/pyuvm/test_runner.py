#!/usr/bin/env python3
"""
Tiny GPU pyuvm Test Runner
Runs pyuvm tests with cocotb
"""
import os
import sys
import argparse

# Re-exec with venv python if not already using it
VENV_PYTHON = "/tmp/pyuvm_venv/bin/python"
if sys.executable != VENV_PYTHON and os.path.exists(VENV_PYTHON):
    os.execv(VENV_PYTHON, [VENV_PYTHON] + sys.argv)

# Now we're in the venv
import os
import sys
import argparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cocotb
from cocotb.runner import get_runner


def run_pyuvm_test(test_name="TinyGpuSmokeTest", sim="verilator", waves=False):
    """Run a specific pyuvm test"""
    
    # RTL sources
    rtl_sources = [
        "../rtl/pkg/tiny_gpu_pkg.sv",
        "../rtl/core/tiny_gpu_pe.sv",
        "../rtl/core/tiny_gpu_systolic.sv",
        "../rtl/core/tiny_gpu_scheduler.sv",
        "../rtl/core/tiny_gpu_rom.sv",
        "../rtl/core/tiny_gpu_decoder.sv",
        "../rtl/core/tiny_gpu_register_file.sv",
        "../rtl/core/tiny_gpu_top.sv",
        "../rtl/core/tiny_gpu_axilite.sv",
    ]
    
    # Convert to absolute paths
    base_dir = os.path.dirname(os.path.abspath(__file__))
    rtl_sources = [os.path.join(base_dir, src) for src in rtl_sources]
    
    # Test module
    test_module = "tb.pyuvm.tiny_gpu_test"
    
    runner = get_runner(sim)
    
    # Build
    runner.build(
        verilog_sources=rtl_sources,
        toplevel="tiny_gpu_top",
        build_args=["-Wall", "--trace", "--trace-structs"] if waves else ["-Wall"],
        hdl_toplevel_lang="verilog",
        build_dir=f"sim_build_{test_name}",
    )
    
    # Run
    runner.test(
        toplevel="tiny_gpu_top",
        test_module=test_module,
        test_case=test_name,
        plus_args=["COCOTB_REDUCED_LOG_FMT=1"],
        waves=waves,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Run pyuvm tests for tiny_gpu")
    parser.add_argument("--test", default="TinyGpuSmokeTest", 
                       choices=["TinyGpuSmokeTest", "TinyGpuRandomTest", "TinyGpuDirectedTest", "TinyGpuPerfTest"],
                       help="Test to run")
    parser.add_argument("--sim", default="verilator", choices=["verilator", "icarus"], help="Simulator")
    parser.add_argument("--waves", action="store_true", help="Enable waveform dump")
    
    args = parser.parse_args()
    
    run_pyuvm_test(test_name=args.test, sim=args.sim, waves=args.waves)