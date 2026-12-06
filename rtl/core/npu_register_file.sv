/* verilator lint_off MULTITOP */
module npu_register_file (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        we,
    input  wire [1:0]  warp_id,
    input  wire [4:0]  raddr1,
    input  wire [4:0]  raddr2,
    input  wire [4:0]  waddr,
    input  wire [31:0] wdata,
    
    output wire [31:0] rdata1,
    output wire [31:0] rdata2
);

    // 4 warps by 32 registers of 32-bit width
    reg [31:0] rf [0:3][0:31];

    integer i, j;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 4; i = i + 1) begin
                for (j = 0; j < 32; j = j + 1) begin
                    rf[i][j] <= 32'd0;
                end
            end
        end else if (we && (waddr != 5'd0)) begin
            rf[warp_id][waddr] <= wdata;
        end
    end

    // Asynchronous reads, bypassing register 0 reads immediately to 0
    assign rdata1 = (raddr1 == 5'd0) ? 32'd0 : rf[warp_id][raddr1];
    assign rdata2 = (raddr2 == 5'd0) ? 32'd0 : rf[warp_id][raddr2];

endmodule
