`ifndef NPU_RANDOM_TEST_SV
`define NPU_RANDOM_TEST_SV

class npu_random_test extends npu_random_seq;

    function new(virtual npu_if v);
        super.new();
        set_vif(v);
    endfunction

    virtual task run();
        apply_reset();

        $display("Starting random test with %0d iterations", num_iterations);
        super.run();

        $display("Random test completed");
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
