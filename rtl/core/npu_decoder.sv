/* verilator lint_off MULTITOP */
module npu_decoder (
    input  wire [31:0] instruction,
    output reg  [4:0]  dec_opcode,
    output reg  [4:0]  dec_rd,
    output reg  [4:0]  dec_rs1,
    output reg  [4:0]  dec_rs2,
    output reg  [15:0] dec_imm,
    output reg  [3:0]  dec_pred,
    output reg         dec_is_imm
);

    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] inst = instruction;
    /* verilator lint_on UNUSEDSIGNAL */

    always @(*) begin
        // Default assignments to prevent latches
        dec_opcode = inst[31:27];
        dec_rd     = inst[26:22];
        dec_rs1    = 5'd0;
        dec_rs2    = 5'd0;
        dec_imm    = 16'd0;
        dec_pred   = 4'd0;
        dec_is_imm = 1'b0;

        case (dec_opcode)
            5'b00010, // ADD (R-type)
            5'b00100, // MUL (R-type)
            5'b00101, // MAC (R-type)
            5'b10100: // SYNC
            begin
                dec_rs1  = inst[21:17];
                dec_rs2  = inst[16:12];
                dec_pred = inst[11:8];
            end

            5'b10000: // LI (I-type)
            begin
                dec_imm    = inst[21:6];
                dec_pred   = inst[3:0];
                dec_is_imm = 1'b1;
            end

            default: ; // NOP or Unknown (defaults apply)
        endcase
    end

endmodule
