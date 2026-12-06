`ifndef NPU_WB_AGENT_SV
`define NPU_WB_AGENT_SV

class npu_wb_driver;
    virtual npu_if.drv_mp vif;

    function new(virtual npu_if.drv_mp v);
        vif = v;
    endfunction

    task drive_txn(npu_pkg::wb_txn txn);
        @(vif.cb_drv);
        vif.cb_drv.wbs_stb_i <= 1'b0;
        vif.cb_drv.wbs_cyc_i <= 1'b0;
        vif.cb_drv.wbs_we_i  <= 1'b0;
        vif.cb_drv.wbs_sel_i <= 4'h0;
        vif.cb_drv.wbs_adr_i <= 32'h0;
        vif.cb_drv.wbs_dat_i <= 32'h0;

        case (txn.txn_type)
            npu_pkg::TXN_WRITE: begin
                @(vif.cb_drv);
                vif.cb_drv.wbs_stb_i <= 1'b1;
                vif.cb_drv.wbs_cyc_i <= 1'b1;
                vif.cb_drv.wbs_we_i  <= 1'b1;
                vif.cb_drv.wbs_sel_i <= txn.sel;
                vif.cb_drv.wbs_adr_i <= {24'h30_00_00, txn.addr};
                vif.cb_drv.wbs_dat_i <= txn.data;

                // Wait for ACK
                do begin
                    @(vif.cb_drv);
                end while (!vif.cb_drv.wbs_ack_o);

                @(vif.cb_drv);
                vif.cb_drv.wbs_stb_i <= 1'b0;
                vif.cb_drv.wbs_cyc_i <= 1'b0;
                vif.cb_drv.wbs_we_i  <= 1'b0;
                vif.cb_drv.wbs_sel_i <= 4'h0;
            end

            npu_pkg::TXN_READ: begin
                @(vif.cb_drv);
                vif.cb_drv.wbs_stb_i <= 1'b1;
                vif.cb_drv.wbs_cyc_i <= 1'b1;
                vif.cb_drv.wbs_we_i  <= 1'b0;
                vif.cb_drv.wbs_sel_i <= txn.sel;
                vif.cb_drv.wbs_adr_i <= {24'h30_00_00, txn.addr};

                // Wait for ACK
                do begin
                    @(vif.cb_drv);
                end while (!vif.cb_drv.wbs_ack_o);

                txn.rdata = vif.cb_drv.wbs_dat_o;
                txn.ack   = vif.cb_drv.wbs_ack_o;

                @(vif.cb_drv);
                vif.cb_drv.wbs_stb_i <= 1'b0;
                vif.cb_drv.wbs_cyc_i <= 1'b0;
                vif.cb_drv.wbs_sel_i <= 4'h0;
            end

            npu_pkg::TXN_RESET: begin
                @(vif.cb_drv);
                vif.cb_drv.wbs_stb_i <= 1'b0;
                vif.cb_drv.wbs_cyc_i <= 1'b0;
                vif.cb_drv.wbs_we_i  <= 1'b0;
                vif.cb_drv.wbs_sel_i <= 4'h0;
                repeat (10) @(vif.cb_drv);
            end

            default: ;
        endcase
    endtask

endclass


class npu_wb_monitor;
    virtual npu_if.mon_mp vif;
    mailbox #(npu_pkg::wb_txn) mbx;

    function new(virtual npu_if.mon_mp v, mailbox #(npu_pkg::wb_txn) m);
        vif = v;
        mbx = m;
    endfunction

    task run();
        npu_pkg::wb_txn txn;
        forever begin
            @(vif.cb_mon);
            if (vif.cb_mon.wbs_stb_i && vif.cb_mon.wbs_cyc_i) begin
                txn = new();
                txn.addr = vif.cb_mon.wbs_adr_i[7:0];
                txn.data = vif.cb_mon.wbs_dat_i;
                txn.sel  = vif.cb_mon.wbs_sel_i;
                txn.txn_type = vif.cb_mon.wbs_we_i ? npu_pkg::TXN_WRITE : npu_pkg::TXN_READ;

                // Wait for ACK
                do begin
                    @(vif.cb_mon);
                end while (!vif.cb_mon.wbs_ack_o);

                txn.rdata = vif.cb_mon.wbs_dat_o;
                txn.ack   = vif.cb_mon.wbs_ack_o;
                mbx.put(txn);
            end
        end
    endtask

endclass


class npu_wb_agent;
    npu_wb_driver driver;
    npu_wb_monitor monitor;
    mailbox #(npu_pkg::wb_txn) mbx;

    function new(virtual npu_if.drv_mp drv_vif, virtual npu_if.mon_mp mon_vif);
        mbx = new();
        driver  = new(drv_vif);
        monitor = new(mon_vif, mbx);
    endfunction

endclass

`endif
