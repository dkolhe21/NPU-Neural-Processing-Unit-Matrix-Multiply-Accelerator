// SPDX-FileCopyrightText: 2020 Efabless Corporation
// SPDX-License-Identifier: Apache-2.0
// Modified for npu AI accelerator integration.
`default_nettype none

module user_project_wrapper #(
    parameter BITS = 32
) (
`ifdef USE_POWER_PINS
    inout vdda1, vdda2, vssa1, vssa2,
    inout vccd1, vccd2, vssd1, vssd2,
`endif
    // Wishbone Slave ports (WB MI A)
    input wb_clk_i,
    input wb_rst_i,
    input wbs_stb_i,
    input wbs_cyc_i,
    input wbs_we_i,
    input [3:0] wbs_sel_i,
    input [31:0] wbs_dat_i,
    input [31:0] wbs_adr_i,
    output wbs_ack_o,
    output [31:0] wbs_dat_o,

    // Logic Analyzer Signals
    input  [127:0] la_data_in,
    output [127:0] la_data_out,
    input  [127:0] la_oenb,

    // IOs
    input  [`MPRJ_IO_PADS-1:0] io_in,
    output [`MPRJ_IO_PADS-1:0] io_out,
    output [`MPRJ_IO_PADS-1:0] io_oeb,

    // Analog
    inout [`MPRJ_IO_PADS-10:0] analog_io,

    // Independent clock
    input   user_clock2,

    // User maskable interrupt signals
    output [2:0] user_irq
);

    // ---- Tie-offs for unused Caravel signals ----
    assign io_out = {(`MPRJ_IO_PADS){1'b0}};
    assign io_oeb = {(`MPRJ_IO_PADS){1'b1}};  // all inputs
    assign user_irq = 3'b000;

    // ---- Status wires ----
    wire npu_busy, npu_done;

    // ---- LA probe mapping ----
    // la_data_out[0] = busy, la_data_out[1] = done, rest tied low
    assign la_data_out = {126'd0, npu_done, npu_busy};

    // ---- NPU core ----
    npu_top u_npu (
        .clk       (wb_clk_i),
        .rst_n     (~wb_rst_i),
        .wbs_stb_i (wbs_stb_i),
        .wbs_cyc_i (wbs_cyc_i),
        .wbs_we_i  (wbs_we_i),
        .wbs_sel_i (wbs_sel_i),
        .wbs_dat_i (wbs_dat_i),
        .wbs_adr_i (wbs_adr_i),
        .wbs_ack_o (wbs_ack_o),
        .wbs_dat_o (wbs_dat_o),
        .busy      (npu_busy),
        .done      (npu_done)
    );

endmodule

`default_nettype wire