# ZedBoard XC7Z020-CLG484-1 Constraints for npu_axilite
# Generated from Digilent Zedboard-Master.xdc + AXI-Lite interface
# Only uncomment pins used by your design

# ================================================================
# Clock - PS provides FCLK_CLK0 (typically 100 MHz)
# Connect in block design: Zynq PS FCLK_CLK0 -> npu_axilite.s_axi_aclk
# ================================================================
# create_clock -name sys_clk -period 10.0 [get_ports s_axi_aclk]

# ================================================================
# Reset - Active low, synchronized to s_axi_aclk in block design
# ================================================================
# set_property PACKAGE_PIN <pin> [get_ports s_axi_aresetn]

# ================================================================
# User LEDs (Bank 33, 3.3V) - for status monitoring
# ================================================================
set_property PACKAGE_PIN T22 [get_ports led[0]];  # LD0
set_property PACKAGE_PIN T21 [get_ports led[1]];  # LD1
set_property PACKAGE_PIN U22 [get_ports led[2]];  # LD2
set_property PACKAGE_PIN U21 [get_ports led[3]];  # LD3
set_property PACKAGE_PIN V22 [get_ports led[4]];  # LD4
set_property PACKAGE_PIN W22 [get_ports led[5]];  # LD5
set_property PACKAGE_PIN U19 [get_ports led[6]];  # LD6
set_property PACKAGE_PIN U14 [get_ports led[7]];  # LD7

# ================================================================
# User Push Buttons (Bank 34, 1.8V) - for manual control
# ================================================================
set_property PACKAGE_PIN P16 [get_ports btn_c];  # BTNC
set_property PACKAGE_PIN R16 [get_ports btn_d];  # BTND
set_property PACKAGE_PIN N15 [get_ports btn_l];  # BTNL
set_property PACKAGE_PIN R18 [get_ports btn_r];  # BTNR
set_property PACKAGE_PIN T18 [get_ports btn_u];  # BTNU

# ================================================================
# User DIP Switches (Bank 35, 1.8V) - for configuration
# ================================================================
set_property PACKAGE_PIN F22 [get_ports sw[0]];  # SW0
set_property PACKAGE_PIN G22 [get_ports sw[1]];  # SW1
set_property PACKAGE_PIN H22 [get_ports sw[2]];  # SW2
set_property PACKAGE_PIN F21 [get_ports sw[3]];  # SW3
set_property PACKAGE_PIN H19 [get_ports sw[4]];  # SW4
set_property PACKAGE_PIN H18 [get_ports sw[5]];  # SW5
set_property PACKAGE_PIN H17 [get_ports sw[6]];  # SW6
set_property PACKAGE_PIN M15 [get_ports sw[7]];  # SW7

# ================================================================
# Pmod JA (Bank 13, 3.3V) - for external I/O if needed
# ================================================================
# set_property PACKAGE_PIN Y11  [get_ports pmod_ja[0]];
# set_property PACKAGE_PIN AA11 [get_ports pmod_ja[1]];
# set_property PACKAGE_PIN Y10  [get_ports pmod_ja[2]];
# set_property PACKAGE_PIN AA9  [get_ports pmod_ja[3]];
# set_property PACKAGE_PIN AB11 [get_ports pmod_ja[4]];
# set_property PACKAGE_PIN AB10 [get_ports pmod_ja[5]];
# set_property PACKAGE_PIN AB9  [get_ports pmod_ja[6]];
# set_property PACKAGE_PIN AA8  [get_ports pmod_ja[7]];

# ================================================================
# Pmod JB (Bank 13, 3.3V)
# ================================================================
# set_property PACKAGE_PIN W12 [get_ports pmod_jb[0]];
# set_property PACKAGE_PIN W11 [get_ports pmod_jb[1]];
# set_property PACKAGE_PIN V10 [get_ports pmod_jb[2]];
# set_property PACKAGE_PIN W8  [get_ports pmod_jb[3]];
# set_property PACKAGE_PIN V12 [get_ports pmod_jb[4]];
# set_property PACKAGE_PIN W10 [get_ports pmod_jb[5]];
# set_property PACKAGE_PIN V9  [get_ports pmod_jb[6]];
# set_property PACKAGE_PIN V8  [get_ports pmod_jb[7]];

# ================================================================
# UART (USB-UART bridge) - Bank 34 or 35 depending on revision
# ================================================================
# set_property PACKAGE_PIN <TX_PIN> [get_ports uart_txd];
# set_property PACKAGE_PIN <RX_PIN> [get_ports uart_rxd];

# ================================================================
# I/O Standards
# ================================================================
# Bank 13 (Pmods, Audio, Clock) - fixed 3.3V on ZedBoard
set_property IOSTANDARD LVCMOS33 [get_ports -of_objects [get_iobanks 13]];

# Bank 33 (HDMI, VGA, LEDs) - fixed 3.3V
set_property IOSTANDARD LVCMOS33 [get_ports -of_objects [get_iobanks 33]];

# Bank 34 (Buttons, XADC, USB) - default 1.8V (Vadj jumper J18)
set_property IOSTANDARD LVCMOS18 [get_ports -of_objects [get_iobanks 34]];

# Bank 35 (Switches, XADC AD) - default 1.8V
set_property IOSTANDARD LVCMOS18 [get_ports -of_objects [get_iobanks 35]];

# ================================================================
# Async reset false path
# ================================================================
# set_false_path -from [get_ports s_axi_aresetn]
