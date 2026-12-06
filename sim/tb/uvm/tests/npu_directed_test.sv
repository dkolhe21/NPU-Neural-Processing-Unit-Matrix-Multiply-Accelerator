`ifndef NPU_DIRECTED_TEST_SV
`define NPU_DIRECTED_TEST_SV

class npu_directed_test extends npu_directed_seq;

    function new(virtual npu_if v);
        super.new();
        set_vif(v);
    endfunction

    virtual task run();
        apply_reset();

        $display("Starting directed test suite");
        // Run all directed test modes manually since foreach over enum doesn't work in Verilator
        this.mode = npu_directed_seq::TEST_ZERO_WEIGHTS;
        super.run();
        this.mode = npu_directed_seq::TEST_MAX_WEIGHTS;
        super.run();
        this.mode = npu_directed_seq::TEST_NEG_WEIGHTS;
        super.run();
        this.mode = npu_directed_seq::TEST_ZERO_ACTS;
        super.run();
        this.mode = npu_directed_seq::TEST_ALT_SIGNS;
        super.run();
        this.mode = npu_directed_seq::TEST_BOUNDARY_VALUES;
        super.run();

        $display("Directed test suite completed");
    endtask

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
