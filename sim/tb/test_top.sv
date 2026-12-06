`ifndef TEST_TOP_SV
`define TEST_TOP_SV

module test_top;

    import npu_pkg::*;

    // Clock and reset
    logic clk;
    logic rst_n;

    // Clock generation: 100 MHz (10 ns period)
    initial clk = 0;
    always #5 clk = ~clk;

    // Reset generation
    initial begin
        rst_n = 0;
        repeat (10) @(posedge clk);
        rst_n = 1;
    end

    // Wishbone interface signals
    logic        wbs_stb_i;
    logic        wbs_cyc_i;
    logic        wbs_we_i;
    logic [3:0]  wbs_sel_i;
    logic [31:0] wbs_dat_i;
    logic [31:0] wbs_adr_i;
    logic        wbs_ack_o;
    logic [31:0] wbs_dat_o;

    // Status signals
    logic        busy;
    logic        done;

    // DUT instance
    npu_top u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .wbs_stb_i (wbs_stb_i),
        .wbs_cyc_i (wbs_cyc_i),
        .wbs_we_i  (wbs_we_i),
        .wbs_sel_i (wbs_sel_i),
        .wbs_dat_i (wbs_dat_i),
        .wbs_adr_i (wbs_adr_i),
        .wbs_ack_o (wbs_ack_o),
        .wbs_dat_o (wbs_dat_o),
        .busy      (busy),
        .done      (done)
    );

    // Interface instance
    npu_if vif (
        .clk   (clk),
        .rst_n (rst_n)
    );

    // Connect interface to DUT input signals
    assign vif.wbs_stb_i = wbs_stb_i;
    assign vif.wbs_cyc_i = wbs_cyc_i;
    assign vif.wbs_we_i  = wbs_we_i;
    assign vif.wbs_sel_i = wbs_sel_i;
    assign vif.wbs_dat_i = wbs_dat_i;
    assign vif.wbs_adr_i = wbs_adr_i;

    // Connect interface output signals from DUT
    assign vif.wbs_ack_o = wbs_ack_o;
    assign vif.wbs_dat_o = wbs_dat_o;
    assign vif.busy      = busy;
    assign vif.done      = done;

    // Test selection (can be overridden via plusargs)
    string test_name = "smoke";

    // Tasks for WB access (moved from base_seq for Verilator compatibility)
    task automatic wb_write(input logic [7:0] addr, input logic [31:0] data);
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

    task automatic wb_read(input logic [7:0] addr, output logic [31:0] data);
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

    task automatic poll_done(input int max_cycles = 1000);
        logic [31:0] status;
        repeat (max_cycles) begin
            wb_read(8'h04, status);
            if (status & 32'h2) break;
        end
        if (!(status & 32'h2)) begin
            $error("Timeout waiting for done bit");
        end
    endtask

    task automatic load_weights(input logic signed [7:0] weights [0:15]);
        for (int i = 0; i < 16; i++) begin
            logic [7:0] addr = 8'h20 + i * 4;
            wb_write(addr, {{24{1'b0}}, weights[i]});
        end
    endtask

    task automatic load_acts(input logic signed [7:0] acts [0:3]);
        for (int i = 0; i < 4; i++) begin
            logic [7:0] addr = 8'h08 + i * 4;
            wb_write(addr, {{24{1'b0}}, acts[i]});
        end
    endtask

    task automatic start_accel();
        wb_write(8'h00, 32'h1);
    endtask

    task automatic clear_done();
        wb_write(8'h00, 32'h2);
    endtask

    task automatic read_psums(output logic signed [31:0] psums [0:15]);
        for (int i = 0; i < 16; i++) begin
            logic [7:0] addr = 8'h80 + i * 4;
            logic [31:0] data;
            wb_read(addr, data);
            psums[i] = data;
        end
    endtask

    // Golden model computation
    function automatic void compute_golden(
        input logic signed [7:0] weight [0:15],
        input logic signed [7:0] act [0:3],
        output logic signed [31:0] golden [0:15]
    );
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

    // Smoke test
    task automatic run_smoke_test();
        logic signed [7:0] weight [0:15];
        logic signed [7:0] act [0:3];
        logic signed [31:0] golden [0:15];
        logic signed [31:0] psums [0:15];

        weight = '{1, 2, 3, 4, 5, 6, 7, 8, 2, 3, 1, 0, 4, 1, 2, 3};
        act    = '{10, 20, 30, 40};

        compute_golden(weight, act, golden);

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

    // Directed tests
    task automatic run_directed_tests();
        logic signed [7:0] weight [0:15];
        logic signed [7:0] act [0:3];
        logic signed [31:0] golden [0:15];
        logic signed [31:0] psums [0:15];

        // Test 1: Zero weights
        $display("Running TEST_ZERO_WEIGHTS");
        foreach (weight[i]) weight[i] = 8'sd0;
        foreach (act[i]) act[i] = $urandom_range(-128, 127);
        compute_golden(weight, act, golden);
        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);
        for (int i = 0; i < 16; i++) if (psums[i] !== golden[i]) $error("MISMATCH %0d", i);

        // Test 2: Max weights
        $display("Running TEST_MAX_WEIGHTS");
        foreach (weight[i]) weight[i] = 8'sd127;
        foreach (act[i]) act[i] = 8'sd127;
        compute_golden(weight, act, golden);
        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);
        for (int i = 0; i < 16; i++) if (psums[i] !== golden[i]) $error("MISMATCH %0d", i);

        // Test 3: Negative weights
        $display("Running TEST_NEG_WEIGHTS");
        foreach (weight[i]) weight[i] = -8'sd128;
        foreach (act[i]) act[i] = 8'sd127;
        compute_golden(weight, act, golden);
        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);
        for (int i = 0; i < 16; i++) if (psums[i] !== golden[i]) $error("MISMATCH %0d", i);

        // Test 4: Zero acts
        $display("Running TEST_ZERO_ACTS");
        foreach (weight[i]) weight[i] = $urandom_range(-128, 127);
        foreach (act[i]) act[i] = 8'sd0;
        compute_golden(weight, act, golden);
        load_weights(weight);
        load_acts(act);
        start_accel();
        poll_done();
        read_psums(psums);
        for (int i = 0; i < 16; i++) if (psums[i] !== golden[i]) $error("MISMATCH %0d", i);

        $display("Directed tests completed");
    endtask

    // Random test
    task automatic run_random_test(input int iterations = 20);
        logic signed [7:0] weight [0:15];
        logic signed [7:0] act [0:3];
        logic signed [31:0] golden [0:15];
        logic signed [31:0] psums [0:15];

        for (int iter = 0; iter < iterations; iter++) begin
            // Randomize data
            foreach (weight[i]) weight[i] = $urandom_range(-128, 127);
            foreach (act[i]) act[i] = $urandom_range(-128, 127);

            compute_golden(weight, act, golden);

            $display("Random test iteration %0d/%0d", iter+1, iterations);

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

            clear_done();
        end

        $display("Completed %0d random iterations", iterations);
    endtask

    initial begin
        if ($value$plusargs("TEST=%s", test_name)) begin
            $display("Running test: %s", test_name);
        end else begin
            test_name = "smoke";
            $display("Running default test: %s", test_name);
        end

        // Apply reset (module-level reset already generated, just wait for it)
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
        vif.cb_drv.wbs_adr_i <= 32'h0;
        vif.cb_drv.wbs_dat_i <= 32'h0;
        repeat (15) @(vif.cb_drv);
        $display("Reset complete");

        case (test_name)
            "smoke": run_smoke_test();
            "random": run_random_test(20);
            "directed": run_directed_tests();
            "perf": run_random_test(50);
            default: begin
                $display("Unknown test: %s, running smoke", test_name);
                run_smoke_test();
            end
        endcase

        $display("Test completed successfully");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #1000000; // 1ms timeout
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule

`endif