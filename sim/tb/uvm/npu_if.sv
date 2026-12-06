`ifndef NPU_IF_SV
`define NPU_IF_SV

interface npu_if (
    input wire clk,
    input wire rst_n
);

    // Wishbone input signals (driven by testbench)
    logic        wbs_stb_i;
    logic        wbs_cyc_i;
    logic        wbs_we_i;
    logic [3:0]  wbs_sel_i;
    logic [31:0] wbs_dat_i;
    logic [31:0] wbs_adr_i;

    // Wishbone output signals (driven by DUT)
    logic        wbs_ack_o;
    logic [31:0] wbs_dat_o;

    // Status signals
    logic        busy;
    logic        done;

    // Clocking block for driver (only inputs)
    clocking cb_drv @(posedge clk);
        default input #1 output #1;
        output wbs_stb_i, wbs_cyc_i, wbs_we_i, wbs_sel_i, wbs_dat_i, wbs_adr_i;
        input  wbs_ack_o, wbs_dat_o, busy, done;
    endclocking

    // Clocking block for monitor (all signals)
    clocking cb_mon @(posedge clk);
        default input #1 output #1;
        input wbs_stb_i, wbs_cyc_i, wbs_we_i, wbs_sel_i, wbs_dat_i, wbs_adr_i;
        input wbs_ack_o, wbs_dat_o, busy, done;
    endclocking

    // Modports
    modport drv_mp (clocking cb_drv);
    modport mon_mp (clocking cb_mon);

endinterface

`endif