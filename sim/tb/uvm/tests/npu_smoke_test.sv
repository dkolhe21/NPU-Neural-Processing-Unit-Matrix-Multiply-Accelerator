`ifndef NPU_SMOKE_TEST_SV
`define NPU_SMOKE_TEST_SV

class npu_smoke_test extends npu_base_seq;

    function new(virtual npu_if v);
        super.new();
        set_vif(v);
    endfunction

    virtual task run();
        logic signed [7:0] weight [0:15];
        logic signed [7:0] act    [0:3];
        logic signed [31:0] golden [0:15];
        logic signed [31:0] psums [0:15];

        // Fixed pattern for smoke test
        weight = '{1, 2, 3, 4, 5, 6, 7, 8, 2, 3, 1, 0, 4, 1, 2, 3};
        act    = '{10, 20, 30, 40};

        // Compute golden
        for (int i = 0; i < 4; i++) begin
            for (int j = 0; j < 4; j++) begin
                int idx = i * 4 + j;
                logic signed [31:0] acc = 0;
                for (int k = 0; k <= i; k++) begin
                    acc += $signed(act[k]) * $signed(weight[k * 4 + j]);
                end
                golden[idx] = acc;
            end
        end

        apply_reset();

        $display("Starting smoke test");

        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);

        $display("Got psums=%p", psums);
        $display("Expected golden=%p", golden);

        for (int i = 0; i < 16; i++) begin
            if (psums[i] !== golden[i]) begin
                $error("MISMATCH psum[%0d]: got=%0d expected=%0d", i, psums[i], golden[i]);
            end else begin
                $display("MATCH psum[%0d]: %0d", i, psums[i]);
            end
        end

        $display("Smoke test completed");
    endtask

    // Need to implement apply_reset for this class
    virtual task apply_reset();
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
        vif.cb_drv.wbs_adr_i <= 32'h0;
        vif.cb_drv.wbs_dat_i <= 32'h0;

        vif.rst_n <= 1'b0;
        repeat (10) @(vif.cb_drv);

        vif.rst_n <= 1'b1;
        repeat (5) @(vif.cb_drv);

        $display("Reset complete");
    endtask

endclass

`endif
