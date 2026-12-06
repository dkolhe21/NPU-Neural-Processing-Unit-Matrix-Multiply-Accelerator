// rtl/core/npu_axilite.sv
// AXI-Lite slave wrapper for npu_top (Wishbone -> AXI-Lite bridge)
`default_nettype none

module npu_axilite #(
    parameter int C_S_AXI_ADDR_WIDTH = 12,
    parameter int C_S_AXI_DATA_WIDTH = 32
) (
    input  wire                        s_axi_aclk,
    input  wire                        s_axi_aresetn,
    
    // AXI-Lite Write Address Channel
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] s_axi_awaddr,
    input  wire                        s_axi_awvalid,
    output wire                        s_axi_awready,
    
    // AXI-Lite Write Data Channel
    input  wire [C_S_AXI_DATA_WIDTH-1:0] s_axi_wdata,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb,
    input  wire                        s_axi_wvalid,
    output wire                        s_axi_wready,
    
    // AXI-Lite Write Response Channel
    output wire [1:0]                  s_axi_bresp,
    output wire                        s_axi_bvalid,
    input  wire                        s_axi_bready,
    
    // AXI-Lite Read Address Channel
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] s_axi_araddr,
    input  wire                        s_axi_arvalid,
    output wire                        s_axi_arready,
    
    // AXI-Lite Read Data Channel
    output wire [C_S_AXI_DATA_WIDTH-1:0] s_axi_rdata,
    output wire [1:0]                  s_axi_rresp,
    output wire                        s_axi_rvalid,
    input  wire                        s_axi_rready,
    
    // Status outputs for PL probing
    output wire                        busy,
    output wire                        done
);

    // ------------------------------------------------------------
    // AXI-Lite to Wishbone Bridge (single combined state machine)
    // ------------------------------------------------------------
    typedef enum logic [2:0] {IDLE, WRITE_ADDR, WRITE_DATA, WRITE_RESP, READ_ADDR, READ_DATA} state_t;
    state_t state, state_n;
    
    reg        wb_we;
    reg [31:0] wb_adr;
    reg [31:0] wb_dat_i;
    reg        wb_stb;
    reg        wb_cyc;
    
    // Wishbone signals to/from npu_top
    wire        wbs_ack_o;
    wire [31:0] wbs_dat_o;
    wire        gpu_busy;
    wire        gpu_done;
    
    assign busy = gpu_busy;
    assign done = gpu_done;
    
    // AXI-Lite handshake registers
    reg awready_r, wready_r, bvalid_r;
    reg arready_r, rvalid_r;
    reg [31:0] rdata_r;
    
    assign s_axi_awready = awready_r;
    assign s_axi_wready  = wready_r;
    assign s_axi_bvalid  = bvalid_r;
    assign s_axi_bresp   = 2'b00;
    assign s_axi_arready = arready_r;
    assign s_axi_rvalid  = rvalid_r;
    assign s_axi_rdata   = rdata_r;
    assign s_axi_rresp   = 2'b00;
    
    // Next-state logic
    always_comb begin
        state_n = state;
        case (state)
            IDLE: begin
                if (s_axi_awvalid && s_axi_wvalid) state_n = WRITE_ADDR;
                else if (s_axi_arvalid)            state_n = READ_ADDR;
            end
            WRITE_ADDR:  if (awready_r)             state_n = WRITE_DATA;
            WRITE_DATA:  if (wready_r && wbs_ack_o) state_n = WRITE_RESP;
            WRITE_RESP:  if (s_axi_bready)          state_n = IDLE;
            READ_ADDR:   if (arready_r && wbs_ack_o) state_n = READ_DATA;
            READ_DATA:   if (s_axi_rready)          state_n = IDLE;
            default:     state_n = IDLE;
        endcase
    end
    
    // Sequential logic
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            state      <= IDLE;
            awready_r  <= 1'b1;
            wready_r   <= 1'b0;
            bvalid_r   <= 1'b0;
            arready_r  <= 1'b0;
            rvalid_r   <= 1'b0;
            rdata_r    <= 32'd0;
            wb_we      <= 1'b0;
            wb_adr     <= 32'd0;
            wb_dat_i   <= 32'd0;
            wb_stb     <= 1'b0;
            wb_cyc     <= 1'b0;
        end else begin
            state <= state_n;
            
            // Default assignments
            awready_r <= 1'b0;
            wready_r  <= 1'b0;
            arready_r <= 1'b0;
            
            case (state)
                IDLE: begin
                    awready_r  <= 1'b1;
                    arready_r  <= 1'b1;
                    wb_stb     <= 1'b0;
                    wb_cyc     <= 1'b0;
                    if (s_axi_awvalid && s_axi_wvalid) begin
                        wb_adr   <= {20'd0, s_axi_awaddr};
                        wb_dat_i <= s_axi_wdata;
                        wb_we    <= 1'b1;
                        wb_stb   <= 1'b1;
                        wb_cyc   <= 1'b1;
                    end else if (s_axi_arvalid) begin
                        wb_adr <= {20'd0, s_axi_araddr};
                        wb_we  <= 1'b0;
                        wb_stb <= 1'b1;
                        wb_cyc <= 1'b1;
                    end
                end
                
                WRITE_ADDR: begin
                    wready_r <= 1'b1;
                    if (!wbs_ack_o) begin
                        wb_stb <= 1'b1;
                        wb_cyc <= 1'b1;
                    end
                end
                
                WRITE_DATA: begin
                    if (wbs_ack_o) begin
                        wb_stb   <= 1'b0;
                        wb_cyc   <= 1'b0;
                        bvalid_r <= 1'b1;
                    end
                end
                
                WRITE_RESP: begin
                    if (s_axi_bready) bvalid_r <= 1'b0;
                end
                
                READ_ADDR: begin
                    if (wbs_ack_o) begin
                        wb_stb  <= 1'b0;
                        wb_cyc  <= 1'b0;
                        rdata_r <= wbs_dat_o;
                        rvalid_r <= 1'b1;
                    end
                end
                
                READ_DATA: begin
                    if (s_axi_rready) rvalid_r <= 1'b0;
                end
                
                default: begin
                    // Should not reach here, but safe default
                    awready_r <= 1'b0;
                    wready_r  <= 1'b0;
                    arready_r <= 1'b0;
                end
            endcase
        end
    end
    
    // Suppress unused warning for wstrb (required by AXI-Lite but we do full-word only)
    wire _unused_wstrb = |s_axi_wstrb;
    
    // ------------------------------------------------------------
    // Tiny NPU Core Instance
    // ------------------------------------------------------------
    npu_top u_npu (
        .clk       (s_axi_aclk),
        .rst_n     (s_axi_aresetn),
        .wbs_stb_i (wb_stb),
        .wbs_cyc_i (wb_cyc),
        .wbs_we_i  (wb_we),
        .wbs_sel_i (4'hF),  // Always full word access
        .wbs_dat_i (wb_dat_i),
        .wbs_adr_i (wb_adr),
        .wbs_ack_o (wbs_ack_o),
        .wbs_dat_o (wbs_dat_o),
        .busy      (gpu_busy),
        .done      (gpu_done)
    );

endmodule

`default_nettype wire
