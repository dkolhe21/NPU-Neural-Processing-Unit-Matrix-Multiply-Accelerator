# target_fpga/scripts/run_vivado_zynq.tcl
# Vivado 2023.1+ TCL script for Zynq-7000 (xc7z020clg484-1) block design
# Creates: Zynq PS + npu_axilite AXI-Lite peripheral
# Usage: vivado -mode batch -source run_vivado_zynq.tcl

set proj_name npu_zynq
set proj_dir ./build/${proj_name}
file mkdir $proj_dir

# Create project targeting ZedBoard (xc7z020clg484-1)
create_project ${proj_name} ${proj_dir} -part xc7z020clg484-1 -force

# Add RTL sources
add_files -norecurse [glob ../../rtl/**/*.sv]
add_files -norecurse [glob ../../rtl/**/*.v]

# Add constraints
add_files -fileset constrs_1 ../../target_fpga/constraints/zedboard_npu.xdc

# ================================================================
# Create Block Design
# ================================================================
create_bd_design "system"

# ------------------------------------------------------------------
# Add Zynq7 Processing System (PS)
# ------------------------------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7
set_property -dict [list \
    CONFIG.PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_0 {0.000} \
    CONFIG.PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_1 {0.000} \
    CONFIG.PCW_USE_PMU {0} \
] [get_bd_cells ps7]

# ------------------------------------------------------------------
# Apply Board Preset (ZedBoard) - auto-configures DDR, MIO, clocks
# ------------------------------------------------------------------
apply_bd_automation -rule xilinx.com:board:zedboard:1.0 [get_bd_cells ps7]

# ------------------------------------------------------------------
# Configure PS-PL Clocks: FCLK_CLK0 = 100 MHz for AXI-Lite
# ------------------------------------------------------------------
set_property CONFIG.PCW_FCLK_CLK0_FREQ 100000000 [get_bd_cells ps7]

# Enable AXI GP Slave Interface 0 (S_AXI_GP0) for PL peripherals
# This gives PS master access to PL AXI-Lite slaves
set_property CONFIG.PCW_S_AXI_GP0_ENABLE 1 [get_bd_cells ps7]
set_property CONFIG.PCW_S_AXI_GP0_DATA_WIDTH 32 [get_bd_cells ps7]
set_property CONFIG.PCW_S_AXI_GP0_FREQ 100000000 [get_bd_cells ps7]

# Enable AXI HP Slave Interface 0 (S_AXI_HP0) for high-perf DMA (optional)
# set_property CONFIG.PCW_S_AXI_HP0_ENABLE 1 [get_bd_cells ps7]

# ------------------------------------------------------------------
# Add AXI Interconnect for S_AXI_GP0
# ------------------------------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_interconnect_gp0
set_property CONFIG.NUM_MI 1 [get_bd_cells axi_interconnect_gp0]
set_property CONFIG.NUM_SI 1 [get_bd_cells axi_interconnect_gp0]

# Connect PS S_AXI_GP0 to Interconnect
connect_bd_intf_net [get_bd_intf_pins ps7/S_AXI_GP0] [get_bd_intf_pins axi_interconnect_gp0/S00_AXI]

# ------------------------------------------------------------------
# Add npu_axilite IP (create as IP or add as RTL module)
# Option A: Package as IP (recommended for reuse)
# Option B: Add as RTL module directly in block design
# ------------------------------------------------------------------

# For Option B: Create hierarchical module reference
# First, ensure npu_axilite is synthesized and available
# We'll use create_bd_cell with RTL module

# Create the accelerator instance
create_bd_cell -type module npu_axilite_0 npu_axilite

# Connect AXI-Lite interface
connect_bd_intf_net [get_bd_intf_pins axi_interconnect_gp0/M00_AXI] [get_bd_intf_pins npu_axilite_0/s_axi]

# Connect clock and reset
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins npu_axilite_0/s_axi_aclk]
connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N] [get_bd_pins npu_axilite_0/s_axi_aresetn]

# ------------------------------------------------------------------
# Connect status LEDs to PL I/O
# ------------------------------------------------------------------
# Create LED output ports on block design
create_bd_port -dir O -from 7 -to 0 led
connect_bd_net [get_bd_pins npu_axilite_0/busy] [get_bd_pins led[0]]
connect_bd_net [get_bd_pins npu_axilite_0/done] [get_bd_pins led[1]]
# led[7:2] tied low for now
create_bd_net gnd_net
connect_bd_net gnd_net [get_bd_pins led[2]] [get_bd_pins led[3]] [get_bd_pins led[4]] [get_bd_pins led[5]] [get_bd_pins led[6]] [get_bd_pins led[7]]

# ------------------------------------------------------------------
# Validate and Save Block Design
# ------------------------------------------------------------------
validate_bd_design
save_bd_design

# ------------------------------------------------------------------
# Create HDL Wrapper
# ------------------------------------------------------------------
make_wrapper -files [get_files ${proj_dir}/system/system.bd] -top

# Set top module
set_property top system [current_fileset]
set_property top system [current_fileset -simset]

# ------------------------------------------------------------------
# Synthesis and Implementation
# ------------------------------------------------------------------
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# Open implementation run
open_run impl_1

# Set performance strategy
set_property strategy Performance_ExtraTimingOpt [get_runs impl_1]
set_property steps.phys_opt_design.is_enabled true [get_runs impl_1]

# Run implementation through bitstream
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

# ------------------------------------------------------------------
# Export Bitstream and Hardware Handoff
# ------------------------------------------------------------------
write_bitstream -force ${proj_dir}/${proj_name}.bit

# Export XSA for Vitis/PYNQ
write_hw_platform -force -fixed -include_bit -output ${proj_dir}/${proj_name}.xsa

puts "=========================================="
puts "Build complete!"
puts "Bitstream: ${proj_dir}/${proj_name}.bit"
puts "XSA: ${proj_dir}/${proj_name}.xsa"
puts "=========================================="
