`ifndef NPU_INT_IF_SV
`define NPU_INT_IF_SV

interface npu_int_if (
    input wire clk,
    input wire rst_n
);
    logic done;

    modport mon_mp (
        input done
    );

endinterface

`endif
