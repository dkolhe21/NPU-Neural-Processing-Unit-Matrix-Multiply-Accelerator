`ifndef NPU_LSU_AGENT_SV
`define NPU_LSU_AGENT_SV

class npu_lsu_driver;
    virtual npu_lsu_if.drv_mp vif;

    function new(virtual npu_lsu_if.drv_mp v);
        vif = v;
    endfunction

    task drive_txn(npu_pkg::lsu_txn txn);
        @(vif.clk);
        vif.req_vld   <= 1'b1;
        vif.req_we    <= txn.we;
        vif.req_addr  <= txn.addr;
        vif.req_wdata <= txn.wdata;

        // Wait for ready
        do begin
            @(vif.clk);
        end while (!vif.req_rdy);

        txn.rdata = vif.req_rdata;
        txn.ready = vif.req_rdy;

        @(vif.clk);
        vif.req_vld <= 1'b0;
    endtask

endclass


class npu_lsu_monitor;
    virtual npu_lsu_if.mon_mp vif;
    mailbox #(npu_pkg::lsu_txn) mbx;

    function new(virtual npu_lsu_if.mon_mp v, mailbox #(npu_pkg::lsu_txn) m);
        vif = v;
        mbx = m;
    endfunction

    task run();
        npu_pkg::lsu_txn txn;
        forever begin
            @(vif.clk);
            if (vif.req_vld) begin
                txn = new();
                txn.bank_id = vif.req_addr[3:2];
                txn.we      = vif.req_we;
                txn.addr    = vif.req_addr;
                txn.wdata   = vif.req_wdata;

                // Wait for ready
                do begin
                    @(vif.clk);
                end while (!vif.req_rdy);

                txn.rdata = vif.req_rdata;
                txn.ready = vif.req_rdy;
                mbx.put(txn);
            end
        end
    endtask

endclass


class npu_lsu_agent;
    npu_lsu_driver driver;
    npu_lsu_monitor monitor;
    mailbox #(npu_pkg::lsu_txn) mbx;
    int bank_id;

    function new(
        virtual npu_lsu_if.drv_mp drv_vif,
        virtual npu_lsu_if.mon_mp mon_vif,
        int b_id
    );
        bank_id = b_id;
        mbx = new();
        driver  = new(drv_vif);
        monitor = new(mon_vif, mbx);
    endfunction

endclass

`endif
