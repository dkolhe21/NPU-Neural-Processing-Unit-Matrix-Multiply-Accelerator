// rtl/mem/npu_sram_wrapper.sv
// Target-agnostic SRAM wrapper. Selects impl via Verilog macro.

module npu_sram_wrapper #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 32,
    parameter DEPTH      = 256
) (
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     cs,
    input  wire                     we,
    input  wire [ADDR_WIDTH-1:0]    addr,
    input  wire [DATA_WIDTH-1:0]    wdata,
    output reg  [DATA_WIDTH-1:0]    rdata
);

`ifdef SKY130_HARD_MACRO
    // -----------------------------------------------------------------
    // Sky130 path: instantiate prebuilt hard macro (no fabric flops).
    // For OpenLane: set EXTRA_LEFS / EXTRA_GDS_FILES in config.json.
    // -----------------------------------------------------------------
    sky130_sram_1kbyte_1rw1r_32x256_8 #(
        // Vendor-specific params; see sky130_sram_macros README
    ) u_sram (
        .clk0   (clk),
        .csb0   (~cs),
        .web0   (~we),
        .addr0  (addr),
        .din0   (wdata),
        .dout0  (rdata)
    );

`else
    // -----------------------------------------------------------------
    // FPGA path: inferred Block RAM (Vivado infers BRAM36).
    // Standard single-port RAM, byte-write enable optional.
    // -----------------------------------------------------------------
    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (cs) begin
            if (we)  mem[addr] <= wdata;
            else     rdata      <= mem[addr];
        end
    end
`endif

endmodule
