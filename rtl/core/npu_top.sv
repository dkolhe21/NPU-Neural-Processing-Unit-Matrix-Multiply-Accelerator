// rtl/core/npu_top.sv
// Wishbone-to-systolic bridge and SIMT core top-level.
`default_nettype none

module npu_top (
    input  wire        clk,
    input  wire        rst_n,

    // Wishbone slave
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire        wbs_stb_i,
    input  wire        wbs_cyc_i,
    input  wire        wbs_we_i,
    input  wire [3:0]  wbs_sel_i,
    input  wire [31:0] wbs_dat_i,
    input  wire [31:0] wbs_adr_i,
    /* verilator lint_on UNUSEDSIGNAL */
    output reg         wbs_ack_o,
    output reg  [31:0] wbs_dat_o,

    // Status for LA probes
    output wire        busy,
    output wire        done
);

    wire wb_valid = wbs_stb_i && wbs_cyc_i && (wbs_adr_i[31:8] == 24'h30_00_00);
    wire [7:0] reg_addr = wbs_adr_i[7:0];

    // Pipeline control registers
    reg        r_start;
    reg        r_busy;
    reg        r_done;
    reg        r_en;
    reg [2:0]  run_cnt;

    assign busy = r_busy;
    assign done = r_done;

    // --- PIPELINE MODULES ---
    
    // Scheduler control registers
    reg [3:0] r_warp_active_set;
    reg [3:0] r_warp_sync_req;
    
    wire        sched_fetch_valid;
    wire [1:0]  sched_fetch_wid;
    wire [31:0] sched_fetch_pc;
    
    // Execution step advances the PC for the executing warp
    reg [1:0] exec_wid;
    reg       exec_valid;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exec_wid   <= 2'd0;
            exec_valid <= 1'b0;
        end else begin
            exec_wid   <= sched_fetch_wid;
            exec_valid <= sched_fetch_valid;
        end
    end

    wire [3:0] warp_pc_step = exec_valid ? (4'b0001 << exec_wid) : 4'd0;

    npu_scheduler u_scheduler (
        .clk             (clk),
        .rst_n           (rst_n),
        .warp_active_set (r_warp_active_set),
        .warp_sync_req   (r_warp_sync_req),
        .warp_pc_step    (warp_pc_step),
        .fetch_valid     (sched_fetch_valid),
        .fetch_wid       (sched_fetch_wid),
        .fetch_pc        (sched_fetch_pc)
    );

    // ROM
    wire [31:0] fetched_instruction;
    npu_rom u_rom (
        .clk                 (clk),
        .fetch_valid         (sched_fetch_valid),
        .fetch_pc            (sched_fetch_pc),
        .fetched_instruction (fetched_instruction)
    );

    // Decoder
    wire [4:0]  dec_opcode;
    wire [4:0]  dec_rd;
    wire [4:0]  dec_rs1;
    wire [4:0]  dec_rs2;
    wire [15:0] dec_imm;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [3:0]  dec_pred;
    wire        dec_is_imm;
    /* verilator lint_on UNUSEDSIGNAL */

    npu_decoder u_decoder (
        .instruction (fetched_instruction),
        .dec_opcode  (dec_opcode),
        .dec_rd      (dec_rd),
        .dec_rs1     (dec_rs1),
        .dec_rs2     (dec_rs2),
        .dec_imm     (dec_imm),
        .dec_pred    (dec_pred),
        .dec_is_imm  (dec_is_imm)
    );

    // Register File
    wire [31:0] rdata1;
    wire [31:0] rdata2;
    reg         rf_we;
    reg  [31:0] rf_wdata;

    npu_register_file u_rf (
        .clk     (clk),
        .rst_n   (rst_n),
        .we      (rf_we & exec_valid),
        .warp_id (exec_wid),
        .raddr1  (dec_rs1),
        .raddr2  (dec_rs2),
        .waddr   (dec_rd),
        .wdata   (rf_wdata),
        .rdata1  (rdata1),
        .rdata2  (rdata2)
    );

    // Execution Steering
    wire is_mul_mac = exec_valid && (dec_opcode == 5'b00100 || dec_opcode == 5'b00101);
    always @(*) begin
        rf_we    = 1'b0;
        rf_wdata = 32'd0;
        if (exec_valid) begin
            if (dec_opcode == 5'b10000) begin // LI
                rf_wdata = {16'd0, dec_imm};
                rf_we    = 1'b1;
            end else if (dec_opcode == 5'b00010) begin // ADD
                rf_wdata = rdata1 + rdata2;
                rf_we    = 1'b1;
            end
        end
    end

    // Systolic interface registers (Wishbone legacy + Execution datapath)
    reg  signed [7:0]  wb_in_a [0:3];
    reg  signed [7:0]  wb_weight_d;
    reg  [3:0]         wb_weight_a;
    reg                wb_weight_we;
    wire signed [31:0] psum_out [0:3][0:3];
    wire signed [16*32-1:0] psum_out_flat;

    wire signed [31:0] wb_in_a_flat;
    genvar gi, gj;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : pack_in
            assign wb_in_a_flat[gi*8 +: 8] = wb_in_a[gi];
            for (gj = 0; gj < 4; gj = gj + 1) begin : unpack_out
                assign psum_out[gi][gj] = psum_out_flat[(gi*4+gj)*32 +: 32];
            end
        end
    endgenerate

    wire [31:0] final_in_a_flat = is_mul_mac ? {4{rdata1[7:0]}} : wb_in_a_flat;
    wire [7:0]  final_weight_d  = is_mul_mac ? rdata2[7:0]      : wb_weight_d;
    
    npu_systolic u_systolic (
        .clk           (clk),
        .rst_n         (rst_n),
        .en            (r_en | is_mul_mac),
        .weight_d      (final_weight_d),
        .weight_a      (wb_weight_a),
        .weight_we     (wb_weight_we),
        .in_a_flat     (final_in_a_flat),
        .psum_out_flat (psum_out_flat)
    );

    // Derived word index for each register region
    /* verilator lint_off UNUSEDSIGNAL */
    wire [7:0] in_a_idx_full   = ((reg_addr - 8'h08) >> 2);
    wire [7:0] weight_idx_full = ((reg_addr - 8'h20) >> 2);
    wire [7:0] psum_idx_full   = ((reg_addr - 8'h80) >> 2);

    wire [3:0] in_a_idx   = in_a_idx_full[3:0];
    wire [3:0] weight_idx = weight_idx_full[3:0];
    wire [3:0] psum_idx   = psum_idx_full[3:0];
    /* verilator lint_on UNUSEDSIGNAL */

    // Wishbone transaction
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wbs_ack_o <= 1'b0;
            wbs_dat_o <= 32'd0;
            r_start   <= 1'b0;
            r_busy    <= 1'b0;
            r_done    <= 1'b0;
            r_en      <= 1'b0;
            run_cnt   <= 3'd0;
            wb_weight_we <= 1'b0;
            wb_weight_a  <= 4'd0;
            wb_weight_d  <= 8'sd0;
            wb_in_a[0]   <= 8'sd0;
            wb_in_a[1]   <= 8'sd0;
            wb_in_a[2]   <= 8'sd0;
            wb_in_a[3]   <= 8'sd0;
            r_warp_active_set <= 4'd0;
            r_warp_sync_req   <= 4'd0;
        end else begin
            wbs_ack_o <= 1'b0;
            wb_weight_we <= 1'b0;
            r_warp_active_set <= 4'd0;
            r_warp_sync_req   <= 4'd0;

            // Run counter — drives the systolic pipeline
            if (r_start) begin
                r_start <= 1'b0;
                r_busy  <= 1'b1;
                r_done  <= 1'b0;
                r_en    <= 1'b1;
                run_cnt <= 3'd7;  // N+N-1 = 7 cycles for full 4×4 pipeline fill
            end else if (run_cnt != 0) begin
                run_cnt <= run_cnt - 1;
                if (run_cnt == 3'd1) begin
                    r_en   <= 1'b0;
                    r_busy <= 1'b0;
                    r_done <= 1'b1;
                end
            end

            // Wishbone decode
            if (wb_valid && !wbs_ack_o) begin
                wbs_ack_o <= 1'b1;

                if (wbs_we_i) begin
                    if (reg_addr == 8'h00) begin
                        r_start <= wbs_dat_i[0];
                        if (wbs_dat_i[1]) r_done <= 1'b0;
                    end else if (reg_addr >= 8'h08 && reg_addr <= 8'h14) begin
                        wb_in_a[in_a_idx[1:0]] <= wbs_dat_i[7:0];
                    end else if (reg_addr >= 8'h20 && reg_addr <= 8'h5C) begin
                        wb_weight_a  <= weight_idx;
                        wb_weight_d  <= wbs_dat_i[7:0];
                        wb_weight_we <= 1'b1;
                    end else if (reg_addr == 8'hC0) begin
                        r_warp_active_set <= wbs_dat_i[3:0];
                    end else if (reg_addr == 8'hC4) begin
                        r_warp_sync_req <= wbs_dat_i[3:0];
                    end
                end else begin
                    if (reg_addr == 8'h04) begin
                        wbs_dat_o <= {30'd0, r_done, r_busy};
                    end else if (reg_addr >= 8'h80 && reg_addr <= 8'hBC) begin
                        wbs_dat_o <= psum_out[psum_idx[3:2]][psum_idx[1:0]];
                    end else if (reg_addr == 8'hC0) begin
                        wbs_dat_o <= {30'd0, sched_fetch_wid};
                    end else if (reg_addr == 8'hC4) begin
                        wbs_dat_o <= {31'd0, sched_fetch_valid};
                    end else if (reg_addr == 8'hC8) begin
                        wbs_dat_o <= sched_fetch_pc;
                    end else begin
                        wbs_dat_o <= 32'd0;
                    end
                end
            end
        end
    end

endmodule
