/* verilator lint_off MULTITOP */
module npu_rom (
    input  wire        clk,
    input  wire        fetch_valid,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [31:0] fetch_pc,
    /* verilator lint_on UNUSEDSIGNAL */
    output reg  [31:0] fetched_instruction
);

    // 256 words x 32-bit = 1 KB instruction memory
    reg [31:0] rom_array [0:255];

    initial begin
        $readmemh("program.hex", rom_array);
        // Initialize with NOPs if file not found
        for (int i = 0; i < 256; i++) begin
            if (rom_array[i] === 32'hxxxxxxxx) rom_array[i] = 32'h00000000;
        end
    end

    // Word-aligned fetch pointer
    wire [7:0] word_addr = fetch_pc[9:2];

    always @(posedge clk) begin
        if (fetch_valid) begin
            fetched_instruction <= rom_array[word_addr];
        end
    end

endmodule
