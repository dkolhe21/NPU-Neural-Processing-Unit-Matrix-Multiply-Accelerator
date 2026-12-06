`ifndef NPU_RANDOM_SEQ_SV
`define NPU_RANDOM_SEQ_SV

class npu_random_seq extends npu_base_seq;

    rand int num_iterations;
    rand bit test_warp_regs;
    rand bit test_scheduler;

    constraint c_iterations { num_iterations inside {[10:50]}; }
    constraint c_flags { test_warp_regs dist {1:=3, 0:=1}; test_scheduler dist {1:=2, 0:=1}; }

    function new();
        super.new();
    endfunction

    virtual task run();
        for (int iter = 0; iter < num_iterations; iter++) begin
            logic signed [7:0] weight [0:15];
            logic signed [7:0] act    [0:3];
            logic signed [31:0] golden [0:15];
            logic signed [31:0] psums [0:15];

            // Randomize data
            if (!this.randomize()) begin
                $error("Randomization failed");
                return;
            end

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

            $display("Iteration %0d/%0d", iter+1, num_iterations);

            load_weights(weight);
            load_acts(act);
            start_accel();
            poll_done();
            read_psums(psums);

            for (int i = 0; i < 16; i++) begin
                if (psums[i] !== golden[i]) begin
                    $error("Iter %0d MISMATCH psum[%0d]: got=%0d exp=%0d", iter, i, psums[i], golden[i]);
                end
            end

            // Optional: test warp registers
            if (test_warp_regs) begin
                logic [31:0] warp_set_val = $urandom_range(0, 15);
                logic [31:0] warp_set_read;
                wb_write(8'hC0, warp_set_val);
                wb_read(8'hC0, warp_set_read);
                if (warp_set_read[3:0] !== warp_set_val[3:0]) begin
                    $error("WARP_SET mismatch: wrote=%0h read=%0h", warp_set_val, warp_set_read);
                end
            end

            // Optional: test scheduler PC read
            if (test_scheduler) begin
                logic [31:0] fetch_pc;
                wb_read(8'hC8, fetch_pc);
                $display("Scheduler fetch_pc=0x%08h", fetch_pc);
            end

            // Clear done for next iteration
            clear_done();
        end

        $display("Completed %0d random iterations", num_iterations);
    endtask

endclass

`endif
