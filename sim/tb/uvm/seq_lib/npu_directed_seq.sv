`ifndef NPU_DIRECTED_SEQ_SV
`define NPU_DIRECTED_SEQ_SV

class npu_directed_seq extends npu_base_seq;

    typedef enum logic [2:0] {
        TEST_ZERO_WEIGHTS    = 3'b000,
        TEST_MAX_WEIGHTS     = 3'b001,
        TEST_NEG_WEIGHTS     = 3'b010,
        TEST_ZERO_ACTS       = 3'b011,
        TEST_ALT_SIGNS       = 3'b100,
        TEST_BOUNDARY_VALUES = 3'b101
    } test_mode_e;

    rand test_mode_e mode;

    function new();
        super.new();
    endfunction

    virtual task run();
        logic signed [7:0] weight [0:15];
        logic signed [7:0] act    [0:3];
        logic signed [31:0] golden [0:15];
        logic signed [31:0] psums [0:15];

        // Generate test pattern based on mode
        case (mode)
            TEST_ZERO_WEIGHTS: begin
                foreach (weight[i]) weight[i] = 8'sd0;
                foreach (act[i]) act[i] = $urandom_range(-128, 127);
            end
            TEST_MAX_WEIGHTS: begin
                foreach (weight[i]) weight[i] = 8'sd127;
                foreach (act[i]) act[i] = 8'sd127;
            end
            TEST_NEG_WEIGHTS: begin
                foreach (weight[i]) weight[i] = -8'sd128;
                foreach (act[i]) act[i] = 8'sd127;
            end
            TEST_ZERO_ACTS: begin
                foreach (weight[i]) weight[i] = $urandom_range(-128, 127);
                foreach (act[i]) act[i] = 8'sd0;
            end
            TEST_ALT_SIGNS: begin
                foreach (weight[i]) weight[i] = (i % 2 == 0) ? 8'sd100 : -8'sd100;
                foreach (act[i]) act[i] = (i % 2 == 0) ? 8'sd50 : -8'sd50;
            end
            TEST_BOUNDARY_VALUES: begin
                weight[0] = 8'sd127;  weight[1] = 8'sd127;  weight[2] = 8'sd127;  weight[3] = 8'sd127;
                weight[4] = -8'sd128; weight[5] = -8'sd128; weight[6] = -8'sd128; weight[7] = -8'sd128;
                weight[8] = 8'sd1;    weight[9] = 8'sd1;    weight[10] = 8'sd1;   weight[11] = 8'sd1;
                weight[12] = -8'sd1;  weight[13] = -8'sd1;  weight[14] = -8'sd1;  weight[15] = -8'sd1;
                act[0] = 8'sd127;  act[1] = -8'sd128; act[2] = 8'sd1;    act[3] = -8'sd1;
            end
            default: begin
                foreach (weight[i]) weight[i] = 8'sd1;
                foreach (act[i]) act[i] = 8'sd1;
            end
        endcase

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

        $display("Running directed test: %s", mode.name());

        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);

        for (int i = 0; i < 16; i++) begin
            if (psums[i] !== golden[i]) begin
                $error("Mode %s MISMATCH psum[%0d]: got=%0d exp=%0d", mode.name(), i, psums[i], golden[i]);
            end else begin
                $display("Mode %s MATCH psum[%0d]: %0d", mode.name(), i, psums[i]);
            end
        end

        clear_done();
    endtask

endclass

`endif
