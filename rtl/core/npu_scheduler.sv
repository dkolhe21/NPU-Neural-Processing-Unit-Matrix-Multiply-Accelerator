module npu_scheduler #(
    parameter NW = 4
)(
    input  wire        clk,
    input  wire        rst_n,

    // Control
    input  wire [NW-1:0] warp_active_set,
    input  wire [NW-1:0] warp_sync_req,
    input  wire [NW-1:0] warp_pc_step,

    // Scheduler output
    output wire              fetch_valid,
    output wire [1:0]        fetch_wid,
    output wire [31:0]       fetch_pc
);

    reg [31:0] warp_pc [0:NW-1];
    reg [NW-1:0] warp_active;
    reg [NW-1:0] warp_stalled;
    
    // Round-robin state
    reg [1:0] rr_ptr;

    // SYNC barrier condition: all active warps are stalled
    wire barrier_met = (warp_stalled == warp_active) && (|warp_active);

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            warp_active  <= '0;
            warp_stalled <= '0;
            rr_ptr       <= '0;
            for (i = 0; i < NW; i = i + 1) warp_pc[i] <= '0;
        end else begin
            // 1. Activate warps (simple OR for minimal support)
            warp_active <= warp_active | warp_active_set;

            // 2. Advance PCs
            for (i = 0; i < NW; i = i + 1) begin
                if (warp_pc_step[i]) warp_pc[i] <= warp_pc[i] + 32'd4;
            end

            // 3. Handle SYNC and barrier release
            if (barrier_met) begin
                warp_stalled <= '0; // Unstall all
            end else begin
                warp_stalled <= warp_stalled | (warp_sync_req & warp_active);
            end

            // 4. Round-robin pointer update (simple increment)
            rr_ptr <= rr_ptr + 2'd1;
        end
    end

    // Combinational pick of the active, non-stalled warp (ponytail: test all 4 statically)
    wire [NW-1:0] ready = warp_active & ~warp_stalled;
    
    // Fixed priority selection wrapped in round-robin offset
    // (Ponytail lite: a 4-input arbiter is trivial enough to write out manually)
    wire [1:0] pick_wid = ready[rr_ptr]           ? rr_ptr :
                          ready[rr_ptr + 2'd1]    ? rr_ptr + 2'd1 :
                          ready[rr_ptr + 2'd2]    ? rr_ptr + 2'd2 :
                                                    rr_ptr + 2'd3;

    assign fetch_valid = |ready;
    assign fetch_wid   = pick_wid;
    assign fetch_pc    = warp_pc[pick_wid];

endmodule
