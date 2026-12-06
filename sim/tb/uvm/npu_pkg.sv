`ifndef NPU_PKG_SV
`define NPU_PKG_SV

package npu_pkg;

    // Transaction types
    typedef enum logic [2:0] {
        TXN_WRITE = 3'b000,
        TXN_READ  = 3'b001,
        TXN_RESET = 3'b010
    } txn_type_e;

    // Opcode types matching ISA
    typedef enum logic [4:0] {
        OP_NOP    = 5'b00000,
        OP_MOV    = 5'b00001,
        OP_ADD    = 5'b00010,
        OP_SUB    = 5'b00011,
        OP_MUL    = 5'b00100,
        OP_MAC    = 5'b00101,
        OP_MAD    = 5'b00110,
        OP_AND    = 5'b00111,
        OP_OR     = 5'b01000,
        OP_XOR    = 5'b01001,
        OP_SHL    = 5'b01010,
        OP_SHR    = 5'b01011,
        OP_CMP_EQ = 5'b01100,
        OP_CMP_LT = 5'b01101,
        OP_LDR    = 5'b01110,
        OP_STR    = 5'b01111,
        OP_LI     = 5'b10000,
        OP_LUI    = 5'b10001,
        OP_BR     = 5'b10010,
        OP_BRAZ   = 5'b10011,
        OP_SYNC   = 5'b10100,
        OP_END    = 5'b11111
    } opcode_e;

    // Wishbone transaction
    class wb_txn;
        txn_type_e   txn_type;
        logic [7:0]  addr;
        logic [31:0] data;
        logic [3:0]  sel;
        logic [31:0] rdata;
        logic        ack;

        function new();
            txn_type = TXN_WRITE;
            addr     = 8'h00;
            data     = 32'h0;
            sel      = 4'hF;
            rdata    = 32'h0;
            ack      = 1'b0;
        endfunction

        function string convert2string();
            return $sformatf("WB_TXN: type=%s addr=0x%02h data=0x%08h rdata=0x%08h ack=%b",
                           txn_type.name(), addr, data, rdata, ack);
        endfunction
    endclass

    // Scheduler transaction
    class sched_txn;
        logic [1:0]  warp_id;
        logic [31:0] pc;
        logic        valid;

        function new();
            warp_id = 2'b0;
            pc      = 32'h0;
            valid   = 1'b0;
        endfunction

        function string convert2string();
            return $sformatf("SCHED_TXN: wid=%0d pc=0x%08h valid=%b", warp_id, pc, valid);
        endfunction
    endclass

    // LSU transaction (per-bank)
    class lsu_txn;
        logic [1:0]  bank_id;
        logic        we;
        logic [31:0] addr;
        logic [31:0] wdata;
        logic [31:0] rdata;
        logic        ready;

        function new();
            bank_id = 2'b0;
            we      = 1'b0;
            addr    = 32'h0;
            wdata   = 32'h0;
            rdata   = 32'h0;
            ready   = 1'b0;
        endfunction

        function string convert2string();
            return $sformatf("LSU_TXN: bank=%0d we=%b addr=0x%08h wdata=0x%08h rdata=0x%08h ready=%b",
                           bank_id, we, addr, wdata, rdata, ready);
        endfunction
    endclass

    // Matmul golden transaction
    class matmul_txn;
        logic signed [7:0]  weight [0:15];
        logic signed [7:0]  act    [0:3];
        logic signed [31:0] psum   [0:15];
        logic signed [31:0] golden [0:15];

        function new();
            foreach (weight[i]) weight[i] = 8'sd0;
            foreach (act[i]) act[i] = 8'sd0;
            foreach (psum[i]) psum[i] = 32'sd0;
            foreach (golden[i]) golden[i] = 32'sd0;
        endfunction

        function void compute_golden();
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

        function string convert2string();
            string s = "MATMUL_TXN:\n";
            s = {s, "  Weights: "};
            foreach (weight[i]) s = {s, $sformatf("%0d ", weight[i])};
            s = {s, "\n  Acts: "};
            foreach (act[i]) s = {s, $sformatf("%0d ", act[i])};
            s = {s, "\n  Golden: "};
            foreach (golden[i]) s = {s, $sformatf("%0d ", golden[i])};
            return s;
        endfunction
    endclass

    // Interrupt transaction
    class int_txn;
        logic done_irq;

        function new();
            done_irq = 1'b0;
        endfunction
    endclass

    // Configuration object
    class npu_cfg;
        bit enable_coverage = 1;
        bit enable_assertions = 1;
        int max_latency_cycles = 1000;
        int num_warps = 4;
        int num_banks = 4;

        function new();
        endfunction
    endclass

endpackage

`endif
