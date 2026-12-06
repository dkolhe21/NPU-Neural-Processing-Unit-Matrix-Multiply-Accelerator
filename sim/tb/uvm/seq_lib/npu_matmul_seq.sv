`ifndef NPU_MATMUL_SEQ_SV
`define NPU_MATMUL_SEQ_SV

class npu_matmul_seq extends npu_base_seq;

    rand logic signed [7:0] weight [0:15];
    rand logic signed [7:0] act    [0:3];
    logic signed [31:0]     golden [0:15];

    constraint c_weight_range {
        foreach (weight[i]) weight[i] inside {[-128:127]};
    }

    constraint c_act_range {
        foreach (act[i]) act[i] inside {[-128:127]};
    }

    function new();
        super.new();
    endfunction

    virtual function void compute_golden();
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
    endfunction

    virtual task run();
        logic signed [31:0] psums [0:15];

        compute_golden();

        $display("Starting matmul test with weights=%p acts=%p", weight, act);

        // Phase 1: Load weights
        load_weights(weight);

        // Phase 2: Load activations
        load_acts(act);

        // Phase 3: Start accelerator
        start_accel();

        // Phase 4: Poll for done
        poll_done();

        // Phase 5: Read and verify psums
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

        $display("Matmul test completed");
    endtask

endclass

`endif
