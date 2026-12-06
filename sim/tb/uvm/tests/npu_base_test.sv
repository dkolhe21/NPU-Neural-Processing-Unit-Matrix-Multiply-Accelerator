`ifndef NPU_BASE_TEST_SV
`define NPU_BASE_TEST_SV

class npu_base_test;

    npu_env env;
    npu_pkg::npu_cfg cfg;
    virtual npu_if vif;

    function new(virtual npu_if v);
        vif = v;
        cfg = new();
        env = new(vif.drv_mp, vif.mon_mp);
    endfunction

    virtual task apply_reset();
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
        vif.cb_drv.wbs_adr_i <= 32'h0;
        vif.cb_drv.wbs_dat_i <= 32'h0;

        // Assert reset
        vif.rst_n <= 1'b0;
        repeat (10) @(vif.cb_drv);

        // Deassert reset
        vif.rst_n <= 1'b1;
        repeat (5) @(vif.cb_drv);

        $display("BASE_TEST: Reset complete");
    endtask

endclass

`endif
