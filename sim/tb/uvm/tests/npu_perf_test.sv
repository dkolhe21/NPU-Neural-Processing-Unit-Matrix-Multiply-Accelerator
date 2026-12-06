`ifndef NPU_PERF_TEST_SV
`define NPU_PERF_TEST_SV

class npu_perf_test extends npu_random_seq;

    int total_cycles;
    int matmul_count;

    function new(virtual npu_if v);
        super.new();
        set_vif(v);
        num_iterations = 100;
        test_warp_regs = 0;
        test_scheduler = 0;
    endfunction

    virtual task run();
        int start_time, end_time;

        apply_reset();

        $display("Starting performance test: %0d matmuls", num_iterations);

        start_time = $time;
        super.run();
        end_time = $time;

        total_cycles = (end_time - start_time) / 10; // 10ns period
        matmul_count = num_iterations;

        $display("Performance: %0d matmuls in %0d cycles (%.2f cycles/matmul)",
                    matmul_count, total_cycles, real'(total_cycles)/matmul_count);

        $display("Performance test completed");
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
