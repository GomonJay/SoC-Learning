`timescale 1ns/1ps

module tb_axi4lite_npu_regs;
    localparam logic [31:0] CONTROL_ADDR = 32'h00;
    localparam logic [31:0] STATUS_ADDR  = 32'h04;
    localparam logic [31:0] CONFIG_ADDR  = 32'h08;
    localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10;

    logic aclk = 1'b0, aresetn = 1'b0;
    logic [31:0] awaddr = 32'b0, araddr = 32'b0, wdata = 32'b0;
    logic [2:0] awprot = 3'b0, arprot = 3'b0;
    logic [3:0] wstrb = 4'b0;
    logic awvalid = 1'b0, wvalid = 1'b0, arvalid = 1'b0;
    logic bready = 1'b0, rready = 1'b0;
    logic awready, wready, arready, bvalid, rvalid;
    logic [1:0] bresp, rresp;
    logic [31:0] rdata, config_o;
    logic busy_i = 1'b0, enable_o, start_o;

    int aw_count = 0, w_count = 0, b_count = 0, ar_count = 0, r_count = 0;
    int start_count = 0;
    time last_aw, last_w, last_commit, last_b, last_ar;
    logic previous_b_stall = 1'b0, previous_r_stall = 1'b0;
    logic [1:0] stalled_bresp;
    logic [33:0] stalled_read;

    axi4lite_npu_regs dut (.*);

    always #5 aclk = ~aclk;

    // Sample transfers and outstanding response stability at the interface.
    always @(posedge aclk) begin
        if (aresetn) begin
            if (previous_b_stall && {bvalid, bresp} !== {1'b1, stalled_bresp})
                $fatal(1, "BVALID/BRESP changed under backpressure at t=%0t", $time);
            if (previous_r_stall && {rvalid, rdata, rresp} !== {1'b1, stalled_read})
                $fatal(1, "RVALID/RDATA/RRESP changed under backpressure at t=%0t", $time);
            if (bvalid && (b_count >= aw_count || b_count >= w_count))
                $fatal(1, "B response without an accepted AW/W pair at t=%0t", $time);
            if (rvalid && r_count >= ar_count)
                $fatal(1, "R response without an accepted AR at t=%0t", $time);

            previous_b_stall = bvalid && !bready;
            previous_r_stall = rvalid && !rready;
            stalled_bresp = bresp;
            stalled_read  = {rdata, rresp};

            if (awvalid && awready) begin
                aw_count++;
                last_aw = $time;
            end
            if (wvalid && wready) begin
                w_count++;
                last_w = $time;
            end
            if (dut.write_commit)
                last_commit = $time;
            if (bvalid && bready) begin
                b_count++;
                last_b = $time;
            end
            if (arvalid && arready) begin
                ar_count++;
                last_ar = $time;
            end
            if (rvalid && rready)
                r_count++;
            if (start_o)
                start_count++;
        end
    end

    task automatic send_aw(input logic [31:0] addr, input int delay_cycles);
        repeat (delay_cycles + 1) @(negedge aclk);
        awaddr = addr;
        awvalid = 1'b1;
        @(posedge aclk);
        while (awready !== 1'b1) @(posedge aclk);
        @(negedge aclk);
        awvalid = 1'b0;
        // Inactive payload can change immediately after a handshake.
        awaddr = 32'hFFFF_FFFC;
    endtask

    task automatic send_w(
        input logic [31:0] data, input logic [3:0] strb, input int delay_cycles
    );
        repeat (delay_cycles + 1) @(negedge aclk);
        wdata = data;
        wstrb = strb;
        wvalid = 1'b1;
        @(posedge aclk);
        while (wready !== 1'b1) @(posedge aclk);
        @(negedge aclk);
        wvalid = 1'b0;
        wdata = 32'b0;
        wstrb = 4'b0;
    endtask

    // Enter on a falling edge. Stall the response after it appears if requested.
    task automatic expect_b(input logic [1:0] expected, input int stall_cycles);
        if (stall_cycles > 0) begin
            @(posedge aclk);
            while (bvalid !== 1'b1) @(posedge aclk);
            repeat (stall_cycles - 1) @(posedge aclk);
            @(negedge aclk);
        end
        bready = 1'b1;
        @(posedge aclk);
        while (bvalid !== 1'b1) @(posedge aclk);
        if (bresp !== expected)
            $fatal(1, "BRESP=%b expected=%b at t=%0t", bresp, expected, $time);
        @(negedge aclk);
        bready = 1'b0;
    endtask

    task automatic write_reg(
        input logic [31:0] addr, input logic [31:0] data, input logic [3:0] strb,
        input int aw_delay, input int w_delay, input logic [1:0] expected,
        input int b_stalls
    );
        fork
            send_aw(addr, aw_delay);
            send_w(data, strb, w_delay);
        join
        expect_b(expected, b_stalls);
    endtask

    // Enter and return on falling edges, with one AR handshake in between.
    task automatic send_ar(input logic [31:0] addr);
        araddr = addr;
        arvalid = 1'b1;
        @(posedge aclk);
        while (arready !== 1'b1) @(posedge aclk);
        @(negedge aclk);
        arvalid = 1'b0;
        araddr = 32'hFFFF_FFFC;
    endtask

    task automatic expect_r(
        input logic [31:0] expected_data, input logic [1:0] expected_resp,
        input int stall_cycles
    );
        if (stall_cycles > 0) begin
            @(posedge aclk);
            while (rvalid !== 1'b1) @(posedge aclk);
            repeat (stall_cycles - 1) @(posedge aclk);
            @(negedge aclk);
        end
        rready = 1'b1;
        @(posedge aclk);
        while (rvalid !== 1'b1) @(posedge aclk);
        if ({rdata, rresp} !== {expected_data, expected_resp})
            $fatal(1, "RDATA/RRESP=%08h/%b expected=%08h/%b at t=%0t",
                   rdata, rresp, expected_data, expected_resp, $time);
        @(negedge aclk);
        rready = 1'b0;
    endtask

    task automatic read_reg(
        input logic [31:0] addr, input logic [31:0] expected_data,
        input logic [1:0] expected_resp
    );
        send_ar(addr);
        expect_r(expected_data, expected_resp, 0);
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("axi4lite.vcd");
        $dumpvars(0, tb_axi4lite_npu_regs);

        repeat (2) @(negedge aclk);
        if ({bvalid, rvalid, enable_o, start_o, config_o} !== 36'b0)
            $fatal(1, "Reset outputs were not zero");
        aresetn = 1'b1;
        read_reg(CONTROL_ADDR, 32'h0, OKAY);
        read_reg(CONFIG_ADDR, 32'h0, OKAY);
        $display("CASE: reset CONTROL/CONFIG readback");

        busy_i = 1'b1;
        send_ar(STATUS_ADDR);
        busy_i = 1'b0;
        expect_r(32'h1, OKAY, 2);
        read_reg(STATUS_ADDR, 32'h0, OKAY);
        $display("CASE: STATUS busy snapshots and R backpressure");

        write_reg(CONFIG_ADDR, 32'h1122_3344, 4'b1111, 0, 2, OKAY, 0);
        if (last_aw >= last_w || config_o !== 32'h1122_3344)
            $fatal(1, "AW-first write did not update CONFIG");
        $display("CASE: AW-first write to CONFIG");

        write_reg(CONTROL_ADDR, 32'h3, 4'b0001, 2, 0, OKAY, 2);
        if (last_w >= last_aw || enable_o !== 1'b1 || start_count != 1)
            $fatal(1, "W-first CONTROL write expected enable=1 and exactly one start pulse");
        $display("CASE: W-first CONTROL with B backpressure: W=%0t AW=%0t commit=%0t B=%0t",
                 last_w, last_aw, last_commit, last_b);
        read_reg(CONTROL_ADDR, 32'h1, OKAY);

        write_reg(CONFIG_ADDR, 32'hAABB_CCDD, 4'b0101, 0, 0, OKAY, 0);
        if (last_aw != last_w || config_o !== 32'h11BB_33DD)
            $fatal(1, "Simultaneous AW/W partial CONFIG write failed: %08h", config_o);
        read_reg(CONFIG_ADDR, 32'h11BB_33DD, OKAY);
        $display("CASE: simultaneous AW/W and CONFIG byte merge");

        write_reg(CONFIG_ADDR, 32'hFFFF_FFFF, 4'b0000, 0, 0, OKAY, 0);
        write_reg(CONTROL_ADDR, 32'h2, 4'b0010, 0, 0, OKAY, 0);
        if (config_o !== 32'h11BB_33DD || enable_o !== 1'b1 || start_count != 1)
            $fatal(1, "Masked writes changed CONFIG or CONTROL");
        $display("CASE: zero CONFIG strobe and masked CONTROL side effects");

        write_reg(STATUS_ADDR, 32'hFFFF_FFFF, 4'b1111, 0, 0, SLVERR, 0);
        write_reg(32'h09, 32'hFFFF_FFFF, 4'b1111, 0, 0, SLVERR, 0);
        read_reg(32'h10, 32'h0, SLVERR);
        read_reg(STATUS_ADDR, 32'h0, OKAY);
        read_reg(CONFIG_ADDR, 32'h11BB_33DD, OKAY);
        $display("CASE: SLVERR for read-only, unaligned and unmapped accesses");

        fork
            send_aw(CONFIG_ADDR, 0);
            send_w(32'hCAFE_BABE, 4'b1111, 0);
        join
        send_ar(CONFIG_ADDR);
        expect_b(OKAY, 0);
        expect_r(32'h11BB_33DD, OKAY, 0);
        if (last_ar != last_commit || config_o !== 32'hCAFE_BABE)
            $fatal(1, "Read and write were expected to snapshot/commit on the same edge");
        read_reg(CONFIG_ADDR, 32'hCAFE_BABE, OKAY);
        $display("CASE: same-edge read snapshot returns the old CONFIG value");

        @(negedge aclk);
        if (bvalid !== 1'b0 || rvalid !== 1'b0 ||
            aw_count != 8 || w_count != 8 || b_count != 8 ||
            ar_count != 11 || r_count != 11 || start_count != 1)
            $fatal(1, "Unexpected transfer counts AW/W/B=%0d/%0d/%0d AR/R=%0d/%0d start=%0d",
                   aw_count, w_count, b_count, ar_count, r_count, start_count);
        $display("PASS: AXI4-Lite: %0d writes, %0d reads, %0d start pulse", b_count, r_count, start_count);
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "AXI4-Lite testbench timeout");
    end
endmodule
