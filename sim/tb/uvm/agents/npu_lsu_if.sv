`ifndef NPU_LSU_IF_SV
`define NPU_LSU_IF_SV

interface npu_lsu_if (
    input wire clk,
    input wire rst_n
);
    logic        req_vld;
    logic        req_we;
    logic [31:0] req_addr;
    logic [31:0] req_wdata;
    logic        req_rdy;
    logic [31:0] req_rdata;

    modport drv_mp (
        output req_vld, req_we, req_addr, req_wdata,
        input  req_rdy, req_rdata
    );

    modport mon_mp (
        input req_vld, req_we, req_addr, req_wdata, req_rdy, req_rdata
    );

endinterface

`endif
