// rtl/core/npu_systolic.sv
`default_nettype none

module npu_systolic #(
    parameter XLEN = 8
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 en,

    // Weight loader interface (stationary layout)
    input  wire signed [XLEN-1:0] weight_d,
    input  wire [3:0]           weight_a,
    input  wire                 weight_we,

    // Streaming input boundaries (flattened for Yosys)
    input  wire signed [4*XLEN-1:0] in_a_flat,

    // Accumulator outputs draining out the bottom/sides (flattened for Yosys)
    output wire signed [16*32-1:0] psum_out_flat
);

    wire signed [XLEN-1:0] in_a [0:3];
    wire signed [31:0]     psum_out [0:3][0:3];

    genvar gi, gj;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : flat_in
            assign in_a[gi] = in_a_flat[gi*XLEN +: XLEN];
            for (gj = 0; gj < 4; gj = gj + 1) begin : flat_out
                assign psum_out_flat[(gi*4+gj)*32 +: 32] = psum_out[gi][gj];
            end
        end
    endgenerate


    // Structural interconnect matrices
    wire signed [XLEN-1:0] row_conn [0:3][0:4];
    wire signed [31:0]    w_psum_conn [0:4][0:3];

    // Boundary conditions: Tie inputs to the outer grid faces
    genvar edge_idx;
    generate
        for (edge_idx = 0; edge_idx < 4; edge_idx = edge_idx + 1) begin : g_boundaries
            assign row_conn[edge_idx][0]   = in_a[edge_idx];
            assign w_psum_conn[0][edge_idx] = 32'd0; // Base partial sums start at 0
        end
    endgenerate

    // 2D Mesh Generation
    genvar i, j;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_rows
            for (j = 0; j < 4; j = j + 1) begin : g_cols
                // Local configuration latch per processing element
                reg signed [XLEN-1:0] local_weight;
                always @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        local_weight <= '0;
                    end else if (weight_we && (weight_a == (i * 4 + j))) begin
                        local_weight <= weight_d;
                    end
                end

                npu_pe u_pe (
                    .clk      (clk),
                    .rst_n    (rst_n),
                    .en       (en),
                    .weight   (local_weight),
                    .act_in   (row_conn[i][j]),
                    .psum_in  (w_psum_conn[i][j]),
                    .act_out  (row_conn[i][j+1]),
                    .psum_out (w_psum_conn[i+1][j])
                );

                // Map inner tracking signals directly to final array layout
                assign psum_out[i][j] = w_psum_conn[i+1][j];
            end
        end
    endgenerate

endmodule
