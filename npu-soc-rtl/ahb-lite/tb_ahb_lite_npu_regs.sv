`timescale 1ns/1ps

// 自检覆盖地址期与数据期的重叠、等待、错误响应和寄存器状态。
module tb_ahb_lite_npu_regs;
    localparam logic [31:0] CONTROL = 32'h00;
    localparam logic [31:0] STATUS  = 32'h04;
    localparam logic [31:0] CONFIG  = 32'h08;
    localparam logic [31:0] CONFIG_VALUE = 32'h1234_5678;
    localparam logic [1:0] IDLE = 2'b00, BUSY = 2'b01;
    localparam logic [1:0] NONSEQ = 2'b10, SEQ = 2'b11;
    localparam logic [2:0] WORD = 3'b010, SINGLE = 3'b000;

    logic hclk = 1'b0, hresetn = 1'b0;
    logic hsel = 1'b0, hwrite = 1'b0, busy_i = 1'b0;
    logic [1:0] htrans = IDLE;
    logic [2:0] hsize = WORD, hburst = SINGLE;
    logic [31:0] haddr = '0, hwdata = '0;
    logic hready, hreadyout, hresp, enable_o, start_o;
    logic [31:0] hrdata, config_o;

    bit data_pending;
    int accepted_count, completed_count, error_count, start_count;

    // 单从设备把 HREADYOUT 反馈为总线 HREADY。
    assign hready = hreadyout;
    ahb_lite_npu_regs dut (.*);
    always #5 hclk = ~hclk;

    // 同一就绪沿可以结束旧数据期并接受新地址期。
    always @(posedge hclk) begin
        if (!hresetn) begin
            data_pending    = 1'b0;
            accepted_count  = 0;
            completed_count = 0;
            error_count     = 0;
            start_count     = 0;
        end else begin
            if (start_o)
                start_count++;
            if (hready) begin
                if (data_pending) begin
                    completed_count++;
                    if (hresp)
                        error_count++;
                end
                data_pending = hsel && htrans[1];
                if (data_pending)
                    accepted_count++;
            end
        end
    end

    // 地址控制和写数据独立驱动。调用者只在下降沿变更总线输入。
    task automatic drive_address(
        input logic [31:0] addr,
        input logic        write_access,
        input logic [1:0]  transfer_type = NONSEQ,
        input logic [2:0]  size = WORD,
        input logic [2:0]  burst = SINGLE,
        input logic        select_slave = 1'b1
    );
        haddr  = addr;
        hwrite = write_access;
        htrans = transfer_type;
        hsize  = size;
        hburst = burst;
        hsel   = select_slave;
    endtask

    task automatic drive_idle;
        drive_address(32'b0, 1'b0, IDLE);
    endtask

    // 在采样沿检查握手和读数据，寄存器状态则在该沿更新之后检查。
    task automatic expect_response(input logic ready, input logic error);
        @(posedge hclk);
        if ({hready, hresp} !== {ready, error})
            $fatal(1, "t=%0t HREADY/HRESP=%b%b expected=%b%b, address-phase HADDR=%08h",
                   $time, hready, hresp, ready, error, haddr);
    endtask

    task automatic expect_read(input logic [31:0] data);
        if (hrdata !== data)
            $fatal(1, "t=%0t HRDATA=%08h expected=%08h", $time, hrdata, data);
    endtask

    task automatic expect_registers(
        input logic        enabled,
        input logic        started,
        input logic [31:0] configured
    );
        if ({enable_o, start_o, config_o} !== {enabled, started, configured})
            $fatal(1, "t=%0t enable/start/config=%b/%b/%08h expected=%b/%b/%08h",
                   $time, enable_o, start_o, config_o, enabled, started, configured);
    endtask

    task automatic read_register(
        input logic [31:0] addr,
        input logic [31:0] value,
        input int          waits = 0
    );
        @(negedge hclk);
        drive_address(addr, 1'b0);
        expect_response(1'b1, 1'b0);
        @(negedge hclk);
        drive_idle();
        repeat (waits)
            expect_response(1'b0, 1'b0);
        expect_response(1'b1, 1'b0);
        expect_read(value);
    endtask

    // 检查两拍错误响应，并确认错误写没有修改寄存器。
    task automatic reject_access(
        input logic [31:0] addr,
        input logic        write_access,
        input logic [2:0]  size = WORD,
        input logic [2:0]  burst = SINGLE,
        input logic [1:0]  transfer_type = NONSEQ
    );
        @(negedge hclk);
        drive_address(addr, write_access, transfer_type, size, burst);
        expect_response(1'b1, 1'b0);
        @(negedge hclk);
        drive_idle();
        hwdata = 32'h0000_0002;
        expect_response(1'b0, 1'b1);
        expect_read(32'b0);
        expect_response(1'b1, 1'b1);
        expect_read(32'b0);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        repeat (2) @(negedge hclk);
        expect_registers(1'b0, 1'b0, 32'b0);
        hresetn = 1'b1;

        // 地址线上已经是 STATUS，数据线仍携带上一笔 CONTROL 的写值。
        drive_address(CONTROL, 1'b1);
        expect_response(1'b1, 1'b0);
        $display("TRACE: CONTROL address accepted at %0t", $time);
        #1 expect_registers(1'b0, 1'b0, 32'b0);
        @(negedge hclk);
        drive_address(STATUS, 1'b0);
        hwdata = 32'h3;
        expect_response(1'b1, 1'b0);
        $display("TRACE: CONTROL write completes and STATUS address is accepted at %0t", $time);
        #1 expect_registers(1'b1, 1'b1, 32'b0);
        @(negedge hclk);
        drive_address(CONTROL, 1'b0);
        hwdata = 32'b0;
        expect_response(1'b1, 1'b0);
        expect_read(32'b0);
        #1 expect_registers(1'b1, 1'b0, 32'b0);
        @(negedge hclk);
        drive_idle();
        expect_response(1'b1, 1'b0);
        expect_read(32'h1);
        busy_i = 1'b1;
        read_register(STATUS, 32'h1);
        $display("CASE: reset, pipelined CONTROL write and STATUS/CONTROL reads, one-cycle start");

        // CONFIG 等待时保持旧数据期的写数据和下一笔 STATUS 地址。
        @(negedge hclk);
        drive_address(CONFIG, 1'b1);
        expect_response(1'b1, 1'b0);
        #1 expect_registers(1'b1, 1'b0, 32'b0);
        @(negedge hclk);
        drive_address(STATUS, 1'b0);
        hwdata = CONFIG_VALUE;
        repeat (2) begin
            expect_response(1'b0, 1'b0);
            $display("TRACE: CONFIG data wait with STATUS address held at %0t", $time);
            #1 expect_registers(1'b1, 1'b0, 32'b0);
        end
        expect_response(1'b1, 1'b0);
        $display("TRACE: CONFIG write completes and STATUS address is accepted at %0t", $time);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
        @(negedge hclk);
        drive_idle();
        hwdata = 32'b0;
        expect_response(1'b1, 1'b0);
        expect_read(32'h1);
        read_register(CONFIG, CONFIG_VALUE, 2);
        $display("CASE: CONFIG reads and writes wait twice and release the next address");

        // 第一拍 ERROR 提示主设备取消地址线上的下一笔写入。
        @(negedge hclk);
        drive_address(STATUS, 1'b1);
        expect_response(1'b1, 1'b0);
        @(negedge hclk);
        drive_address(CONTROL, 1'b1);
        hwdata = 32'h2;
        expect_response(1'b0, 1'b1);
        expect_read(32'b0);
        $display("TRACE: STATUS write ERROR first beat at %0t", $time);
        @(negedge hclk);
        drive_idle();
        expect_response(1'b1, 1'b1);
        expect_read(32'b0);
        $display("TRACE: STATUS write ERROR final beat, next address canceled at %0t", $time);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
        @(negedge hclk);
        hwdata = 32'b0;
        expect_response(1'b1, 1'b0);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
        read_register(CONTROL, 32'h1);

        // 非对齐字写和孤立 SEQ 属于健壮性测试，用来检查从设备的拒绝行为。
        reject_access(32'h10, 1'b0);
        reject_access(CONTROL + 32'd1, 1'b1);
        reject_access(CONTROL, 1'b1, 3'b000);
        reject_access(CONTROL, 1'b1, WORD, 3'b011);
        reject_access(CONTROL, 1'b1, WORD, SINGLE, SEQ);
        $display("CASE: two-cycle errors, canceled follow-up, recovery and unsupported requests");

        // 额外注入 BUSY，确认只接收片选有效的 NONSEQ/SEQ 地址期。
        @(negedge hclk);
        drive_address(CONTROL, 1'b1, NONSEQ, WORD, SINGLE, 1'b0);
        expect_response(1'b1, 1'b0);
        @(negedge hclk);
        drive_address(CONTROL, 1'b1, BUSY);
        hwdata = 32'h2;
        expect_response(1'b1, 1'b0);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
        @(negedge hclk);
        drive_idle();
        expect_response(1'b1, 1'b0);
        #1 expect_registers(1'b1, 1'b0, CONFIG_VALUE);
        if (accepted_count != 14 || completed_count != 14 ||
            error_count != 6 || start_count != 1 || data_pending)
            $fatal(1, "Wrong coverage: accepted=%0d completed=%0d errors=%0d starts=%0d pending=%b",
                   accepted_count, completed_count, error_count, start_count, data_pending);
        $display("PASS: %0d AHB-Lite transfers checked (%0d two-cycle errors)",
                 completed_count, error_count);
        $finish;
    end

    initial begin
        #2000;
        $fatal(1, "AHB-Lite lab timed out");
    end
endmodule
