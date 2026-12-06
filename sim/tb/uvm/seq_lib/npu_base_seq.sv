`ifndef NPU_BASE_SEQ_SV
`define NPU_BASE_SEQ_SV

class npu_base_seq;
    protected npu_pkg::npu_cfg cfg;
    protected virtual npu_if vif;

    function new();
        cfg = new();
    endfunction

    virtual function void set_cfg(npu_pkg::npu_cfg c);
        cfg = c;
    endfunction

    virtual function void set_vif(virtual npu_if v);
        vif = v;
    endfunction

    // Write single register
    task wb_write(input logic [7:0] addr, input logic [31:0] data);
        @(vif.cb_drv);
        vif.cb_drv.wbs_stb_i <= 1'b1;
        vif.cb_drv.wbs_cyc_i <= 1'b1;
        vif.cb_drv.wbs_we_i  <= 1'b1;
        vif.cb_drv.wbs_sel_i <= 4'hF;
        vif.cb_drv.wbs_adr_i <= {24'h30_00_00, addr};
        vif.cb_drv.wbs_dat_i <= data;

        // Wait for ACK
        do begin
            @(vif.cb_drv);
        end while (!vif.cb_drv.wbs_ack_o);

        @(vif.cb_drv);
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
    endtask

    // Read single register
    task wb_read(input logic [7:0] addr, output logic [31:0] data);
        @(vif.cb_drv);
        vif.cb_drv.wbs_stb_i <= 1'b1;
        vif.cb_drv.wbs_cyc_i <= 1'b1;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'hF;
        vif.cb_drv.wbs_adr_i <= {24'h30_00_00, addr};

        // Wait for ACK
        do begin
            @(vif.cb_drv);
        end while (!vif.cb_drv.wbs_ack_o);

        data = vif.cb_drv.wbs_dat_o;

        @(vif.cb_drv);
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
    endtask

    // Poll status until done bit set
    task poll_done(input int max_cycles = 1000);
        logic [31:0] status;
        repeat (max_cycles) begin
            wb_read(8'h04, status);
            if (status & 32'h2) break;
        end
        if (!(status & 32'h2)) begin
            $error("Timeout waiting for done bit");
        end
    endtask

    // Load weight matrix (16 INT8 values)
    task load_weights(input logic signed [7:0] weights [0:15]);
        for (int i = 0; i < 16; i++) begin
            logic [7:0] addr = 8'h20 + i * 4;
            wb_write(addr, {{24{1'b0}}, weights[i]});
        end
    endtask

    // Load activation vector (4 INT8 values)
    task load_acts(input logic signed [7:0] acts [0:3]);
        for (int i = 0; i < 4; i++) begin
            logic [7:0] addr = 8'h08 + i * 4;
            wb_write(addr, {{24{1'b0}}, acts[i]});
        end
    endtask

    // Start accelerator
    task start_accel();
        wb_write(8'h00, 32'h1);
    endtask

    // Clear done flag
    task clear_done();
        wb_write(8'h00, 32'h2);
    endtask

    // Read all psums
    task read_psums(output logic signed [31:0] psums [0:15]);
        for (int i = 0; i < 16; i++) begin
            logic [7:0] addr = 8'h80 + i * 4;
            logic [31:0] data;
            wb_read(addr, data);
            psums[i] = data;
        end
    endtask

endclass

`endif
