// rtl/core/npu_pe.sv
(* use_dsp48 = "yes" *)  // Force DSP48E1 inference for INT8 MAC
module npu_pe (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        en,
    input  wire signed [7:0]  weight,
    input  wire signed [7:0]  act_in,
    input  wire signed [31:0] psum_in,
    output reg  signed [7:0]  act_out,
    output reg  signed [31:0] psum_out
);
    // Systolic Processing Element (INT8 MAC) - DSP48E1 optimized
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            act_out  <= 8'd0;
            psum_out <= 32'd0;
        end else if (en) begin
            act_out  <= act_in;
            // Sign-extended MAC with explicit 32-bit casts to silence warnings
            psum_out <= psum_in + (weight * act_in);
        end
    end
endmodule
