# Arty A7-100T — 100 MHz target
create_clock -name sys_clk -period 10.0 [get_ports clk]
create_clock -name uart_clk -period 100.0 [get_ports clk_100mhz]

# Buttons
set_property -dict {PACKAGE_PIN D9 IOSTANDARD LVCMOS33} [get_ports reset]
set_property -dict {PACKAGE_PIN C2 IOSTANDARD LVCMOS33} [get_ports start]

# UART (USB-UART bridge)
set_property -dict {PACKAGE_PIN A9  IOSTANDARD LVCMOS33} [get_ports uart_rxd]
set_property -dict {PACKAGE_PIN D10 IOSTANDARD LVCMOS33} [get_ports uart_txd]

# LEDs (debug)
set_property -dict {PACKAGE_PIN H5 IOSTANDARD LVCMOS33} [get_ports led[0]]
set_property -dict {PACKAGE_PIN J5 IOSTANDARD LVCMOS33} [get_ports led[1]]
set_property -dict {PACKAGE_PIN T9 IOSTANDARD LVCMOS33} [get_ports led[2]]
set_property -dict {PACKAGE_PIN T10 IOSTANDARD LVCMOS33} [get_ports led[3]]

set_false_path -from [get_ports reset]
