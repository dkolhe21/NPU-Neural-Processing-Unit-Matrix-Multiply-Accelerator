`ifndef NPU_INT_AGENT_SV
`define NPU_INT_AGENT_SV

class npu_int_monitor;
    virtual npu_int_if.mon_mp vif;
    mailbox #(npu_pkg::int_txn) mbx;

    function new(virtual npu_int_if.mon_mp v, mailbox #(npu_pkg::int_txn) m);
        vif = v;
        mbx = m;
    endfunction

    task run();
        npu_pkg::int_txn txn;
        logic done_d;
        forever begin
            @(vif.clk);
            done_d = vif.done;
            if (vif.done && !done_d) begin // Rising edge
                txn = new();
                txn.done_irq = 1'b1;
                mbx.put(txn);
            end
        end
    endtask

endclass


class npu_int_agent;
    npu_int_monitor monitor;
    mailbox #(npu_pkg::int_txn) mbx;

    function new(
        virtual npu_int_if.mon_mp mon_vif
    );
        mbx = new();
        monitor = new(mon_vif, mbx);
    endfunction

endclass

`endif
