`timescale 1ns/1ps

module tb_apb_npu_regs;
    logic pclk = 1'b0;
    logic presetn = 1'b0;
    logic psel = 1'b0;
    logic penable = 1'b0;
    logic pwrite = 1'b0;
    logic [31:0] paddr = 32'b0;
    logic [31:0] pwdata = 32'b0;
    logic busy_i = 1'b0;
    logic [31:0] prdata, config_o;
    logic pready, pslverr, enable_o, start_o;

    logic expected_enable = 1'b0;
    logic [31:0] expected_config = 32'b0;
    integer completed_edges = 0;

    apb_npu_regs dut (.*);

    always #5 pclk = ~pclk;

    always @(posedge pclk) begin
        if (presetn && psel && penable && pready)
            completed_edges++;
    end

    task automatic check_outputs(input logic expected_start);
        if ({enable_o, start_o, config_o} !==
            {expected_enable, expected_start, expected_config})
            $fatal(1, "t=%0t ns outputs enable/start/config=%b/%b/%08h expected=%b/%b/%08h",
                   $time, enable_o, start_o, config_o,
                   expected_enable, expected_start, expected_config);
    endtask

    task automatic transfer(
        input logic        write_access,
        input logic [31:0] addr,
        input logic [31:0] data,
        input integer      expected_waits,
        input logic        expected_error,
        input logic [31:0] expected_read
    );
        integer observed_waits;
        logic expected_start;

        // A new transfer can keep PSEL high, but always starts with PENABLE low.
        @(negedge pclk);
        psel    = 1'b1;
        penable = 1'b0;
        pwrite  = write_access;
        paddr   = addr;
        pwdata  = data;

        @(posedge pclk);
        if (pslverr !== 1'b0)
            $fatal(1, "PSLVERR asserted during Setup");
        #1; // Observe the DUT's nonblocking assignments after the edge.
        check_outputs(1'b0);

        @(negedge pclk);
        penable = 1'b1;

        observed_waits = 0;
        @(posedge pclk);
        while (pready === 1'b0) begin
            if (pslverr !== 1'b0)
                $fatal(1, "PSLVERR asserted during a wait cycle");
            observed_waits++;
            if (observed_waits > expected_waits)
                $fatal(1, "addr=%08h stalled longer than %0d expected cycles",
                       addr, expected_waits);
            #1;
            check_outputs(1'b0);
            @(posedge pclk);
        end

        if (pready !== 1'b1 || observed_waits != expected_waits)
            $fatal(1, "addr=%08h PREADY=%b waits=%0d expected waits=%0d",
                   addr, pready, observed_waits, expected_waits);
        if (pslverr !== expected_error)
            $fatal(1, "addr=%08h PSLVERR=%b expected=%b", addr, pslverr, expected_error);
        if (!write_access && !expected_error && prdata !== expected_read)
            $fatal(1, "addr=%08h PRDATA=%08h expected=%08h", addr, prdata, expected_read);

        $display("t=%0t ns %s addr=%08h wait=%0d err=%b data=%08h",
                 $time, write_access ? "WR" : "RD", addr, observed_waits,
                 pslverr, write_access ? pwdata : prdata);
        expected_start = 1'b0;
        if (write_access && !expected_error) begin
            case (addr)
                32'h00: begin
                    expected_enable = data[0];
                    expected_start  = data[1];
                end
                32'h08: expected_config = data;
                default: $fatal(1, "testbench expected a write to unknown addr=%08h", addr);
            endcase
        end
        #1;
        check_outputs(expected_start);
    endtask

    initial begin
        $timeformat(-9, 0, "", 4);
        $dumpfile("apb.vcd");
        $dumpvars(0, tb_apb_npu_regs);

        repeat (2) @(posedge pclk);
        #1;
        check_outputs(1'b0);
        presetn = 1'b1;

        // All transfers below are back-to-back to the same peripheral.
        transfer(0, 32'h00, 32'h0,         0, 0, 32'h0);
        transfer(1, 32'h00, 32'h3,         0, 0, 32'h0);
        transfer(0, 32'h00, 32'h0,         0, 0, 32'h1);
        transfer(0, 32'h04, 32'h0,         0, 0, 32'h0);
        // This models busy becoming high just after the previous clock edge.
        busy_i = 1'b1;
        transfer(0, 32'h04, 32'h0,         0, 0, 32'h1);
        transfer(1, 32'h08, 32'h1234_5678, 2, 0, 32'h0);
        transfer(0, 32'h08, 32'h0,         2, 0, 32'h1234_5678);
        transfer(1, 32'h04, 32'hFFFF_FFFF, 0, 1, 32'h0);
        transfer(1, 32'h09, 32'hFFFF_FFFF, 0, 1, 32'h0);
        transfer(0, 32'h10, 32'h0,         0, 1, 32'h0);
        transfer(1, 32'h00, 32'h0,         0, 0, 32'h0);
        transfer(0, 32'h00, 32'h0,         0, 0, 32'h0);

        @(negedge pclk);
        psel    = 1'b0;
        penable = 1'b0;
        @(posedge pclk);
        #1;
        check_outputs(1'b0);
        if (completed_edges != 12)
            $fatal(1, "expected 12 completion edges, saw %0d", completed_edges);
        $display("PASS: %0d APB transfers checked", completed_edges);
        $finish;
    end

    initial begin
        #1000;
        $fatal(1, "global simulation timeout");
    end
endmodule
