# Run from Vivado tcl shell:  source scripts/run_vivado.tcl
set proj_name npu
set proj_dir  ./build/${proj_name}
file mkdir $proj_dir

create_project ${proj_name} ${proj_dir} -part xc7z020clg484-1
set_property board_part digilentinc.com:zedboard:part0:1.0 [current_project]

# Add all RTL (shared)
add_files -norecurse ../rtl/pkg/npu_pkg.sv
add_files -norecurse ../rtl/core/npu_pe.sv
add_files -norecurse ../rtl/core/npu_systolic.sv
add_files -norecurse ../rtl/core/npu_scheduler.sv
add_files -norecurse ../rtl/core/npu_rom.sv
add_files -norecurse ../rtl/core/npu_decoder.sv
add_files -norecurse ../rtl/core/npu_register_file.sv
add_files -norecurse ../rtl/core/npu_top.sv
add_files -norecurse ../rtl/core/npu_axilite.sv

# Add FPGA-specific top + test (AXI-Lite version)
add_files -norecurse tb/tb_fpga_top.sv

# Constraints (ZedBoard AXI-Lite)
add_files -fileset constrs_1 target_fpga/constraints/zedboard_npu.xdc

# Set top
set_property top tb_fpga_top [current_fileset]
set_property top tb_fpga_top [current_fileset -simset]

# Synthesis with DSP optimization
launch_runs synth_1 -to_step write_bitstream -jobs 4
wait_on_run synth_1

# Bitstream
open_run impl_1
write_bitstream -force ${proj_name}.bit