`timescale 1ns/1ps

// 驱动上游 APB，自检片选、响应和四个外设的独立状态。
module tb_apb_four_peripherals;
    // 四路片选和全局地址。各窗口内的三个寄存器使用相同偏移。
    localparam logic [3:0] A = 4'b0001, B = 4'b0010, C = 4'b0100, D = 4'b1000;
    localparam logic [3:0] NONE = 4'b0000;
    localparam logic [31:0] A_CONTROL = 32'h0000, A_STATUS = 32'h0004, A_CONFIG = 32'h0008;
    localparam logic [31:0] B_CONTROL = 32'h1000, B_STATUS = 32'h1004, B_CONFIG = 32'h1008;
    localparam logic [31:0] C_CONTROL = 32'h2000, C_STATUS = 32'h2004, C_CONFIG = 32'h2008;
    localparam logic [31:0] D_CONTROL = 32'h3000, D_STATUS = 32'h3004, D_CONFIG = 32'h3008;
    localparam logic [31:0] A_VALUE = 32'hA1A2_A3A4, B_VALUE = 32'hB1B2_B3B4;
    localparam logic [31:0] C_VALUE = 32'hC1C2_C3C4, D_VALUE = 32'hD1D2_D3D4;

    logic pclk = 1'b0, presetn = 1'b0;
    logic psel = 1'b0, penable = 1'b0, pwrite = 1'b0;
    logic [31:0] paddr = 32'b0, pwdata = 32'b0;
    logic [31:0] prdata;
    logic pready, pslverr;
    logic [3:0] busy_i = 4'b0110;
    logic [3:0] enable_o, start_o;
    logic [3:0][31:0] config_o;

    // 记录每路使能和配置的期望值，供后续传输逐笔核对。
    logic [3:0] expected_enable = '0;
    logic [3:0][31:0] expected_config = '0;
    int transfers_completed = 0;

    apb_four_peripherals dut (.*);

    always #5 pclk = ~pclk;

    // 只在 Access 完成的上升沿统计一笔传输。
    always @(posedge pclk) begin
        if (presetn && psel && penable && pready)
            transfers_completed++;
    end

    // 核对片选，命中外设时也核对传给它的窗口内偏移。
    task automatic check_route(input logic [3:0] expected_sel);
        if (dut.psel_targets !== expected_sel)
            $fatal(1, "t=%0t address=%08h selects=%b expected=%b",
                   $time, paddr, dut.psel_targets, expected_sel);
        if (expected_sel != NONE && dut.local_paddr !== {20'b0, paddr[11:0]})
            $fatal(1, "t=%0t address=%08h wrong local offset=%08h",
                   $time, paddr, dut.local_paddr);
    endtask

    // 在时钟沿的非阻塞赋值生效后，检查四路寄存器状态和启动脉冲。
    task automatic check_state(input logic [3:0] expected_start);
        if ({enable_o, start_o, config_o} !== {expected_enable, expected_start, expected_config})
            $fatal(1, "t=%0t address=%08h state enable=%b start=%b config=%032h expected=%b/%b/%032h",
                   $time, paddr, enable_o, start_o, config_o,
                   expected_enable, expected_start, expected_config);
    endtask

    // 驱动一笔 APB 传输，分别检查 Setup、Access 等待拍和完成拍。
    task automatic transfer(
        input logic [31:0] addr,
        input logic        write_access,
        input logic [31:0] data,
        input logic [3:0]  expected_sel,
        input int          expected_waits,
        input logic        expected_error,
        input logic [31:0] expected_read
    );
        logic [3:0] expected_start;

        @(negedge pclk);
        // 在下降沿准备 Setup。连续两笔传输之间，上游 PSEL 保持为 1。
        psel    = 1'b1;
        penable = 1'b0;
        paddr   = addr;
        pwrite  = write_access;
        pwdata  = data;

        @(posedge pclk);
        check_route(expected_sel);
        if ({pready, pslverr} !== 2'b00)
            $fatal(1, "t=%0t Setup address=%08h expected no response", $time, addr);
        #1;
        check_state(4'b0);

        @(negedge pclk);
        penable = 1'b1;
        // 等待期间片选保持，PREADY 和 PSLVERR 应为 0。
        repeat (expected_waits) begin
            @(posedge pclk);
            check_route(expected_sel);
            if ({pready, pslverr} !== 2'b00)
                $fatal(1, "t=%0t address=%08h responded during a wait cycle", $time, addr);
            #1;
            check_state(4'b0);
        end

        @(posedge pclk);
        check_route(expected_sel);
        // 在完成沿采样就绪、错误和需要校验的读数据。
        if ({pready, pslverr} !== {1'b1, expected_error})
            $fatal(1, "t=%0t address=%08h got PREADY/PSLVERR=%b%b expected=1%b",
                   $time, addr, pready, pslverr, expected_error);
        if ((!write_access && !expected_error) || expected_sel == NONE) begin
            if (prdata !== expected_read)
                $fatal(1, "t=%0t address=%08h read=%08h expected=%08h",
                       $time, addr, prdata, expected_read);
        end

        expected_start = 4'b0;
        // 合法写只更新选中外设的期望状态，随后核对实际输出。
        if (write_access && !expected_error) begin
            for (int i = 0; i < 4; i++) begin
                if (expected_sel[i]) begin
                    case (addr[11:0])
                        12'h000: begin
                            expected_enable[i] = data[0];
                            expected_start[i]  = data[1];
                        end
                        12'h008: expected_config[i] = data;
                        default: $fatal(1, "Test expected a successful write to undefined address %08h", addr);
                    endcase
                end
            end
        end
        #1;
        check_state(expected_start);
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("apb_multi.vcd");
        $dumpvars(0, tb_apb_four_peripherals);

        repeat (2) @(posedge pclk);
        #1;
        check_state(4'b0);
        presetn = 1'b1;

        transfer(A_CONTROL, 1, 32'h3, A, 0, 0, 32'b0);
        transfer(A_CONTROL, 0, 32'b0, A, 0, 0, 32'h1);
        $display("CASE: same-target A write/read, only A starts");

        transfer(A_CONFIG, 1, A_VALUE, A, 2, 0, 32'b0);
        transfer(B_STATUS, 0, 32'b0, B, 0, 0, 32'h1);
        transfer(A_STATUS, 0, 32'b0, A, 0, 0, 32'h0);
        $display("CASE: A CONFIG waits twice, then fast A-to-B-to-A routing with upstream PSEL held");

        transfer(B_CONTROL, 1, 32'h3, B, 0, 0, 32'b0);
        transfer(B_CONFIG, 1, B_VALUE, B, 2, 0, 32'b0);
        transfer(C_CONTROL, 1, 32'h1, C, 0, 0, 32'b0);
        transfer(C_CONFIG, 1, C_VALUE, C, 2, 0, 32'b0);
        transfer(D_CONTROL, 1, 32'h2, D, 0, 0, 32'b0);
        transfer(D_CONFIG, 1, D_VALUE, D, 2, 0, 32'b0);
        transfer(A_CONFIG, 0, 32'b0, A, 2, 0, A_VALUE);
        transfer(B_CONFIG, 0, 32'b0, B, 2, 0, B_VALUE);
        transfer(C_CONFIG, 0, 32'b0, C, 2, 0, C_VALUE);
        transfer(D_CONFIG, 0, 32'b0, D, 2, 0, D_VALUE);
        transfer(C_STATUS, 0, 32'b0, C, 0, 0, 32'h1);
        transfer(D_STATUS, 0, 32'b0, D, 0, 0, 32'h0);
        $display("CASE: all four banks retain independent CONTROL, STATUS and CONFIG, with two CONFIG waits each");

        transfer(A_STATUS, 1, 32'hFFFF_FFFF, A,    0, 1, 32'b0);
        transfer(32'h1009, 0, 32'b0,        B,    0, 1, 32'b0);
        transfer(32'h4000, 1, 32'h3,        NONE, 0, 1, 32'b0);
        transfer(32'h8000_3004, 0, 32'b0,   NONE, 0, 1, 32'b0);
        $display("CASE: subordinate errors forwarded, unmapped page and high alias complete with error");

        transfer(B_CONTROL, 1, 32'h0, B, 0, 0, 32'b0);
        @(negedge pclk);
        psel   = 1'b0;
        paddr  = B_CONTROL;
        pwrite = 1'b1;
        pwdata = 32'h3;

        // PENABLE 仍为 1，此处检查 PSEL=0 能否取消所有下游片选。
        @(posedge pclk);
        check_route(NONE);
        if ({pready, pslverr, prdata} !== 34'b0)
            $fatal(1, "Deselected bus unexpectedly returned a response");
        #1;
        check_state(4'b0);

        @(negedge pclk);
        penable = 1'b0;
        @(posedge pclk);
        check_route(NONE);
        if ({pready, pslverr, prdata} !== 34'b0)
            $fatal(1, "Idle bus unexpectedly returned a response");
        #1;
        check_state(4'b0);
        $display("CASE: idle and upstream PSEL=0 suppress selection, response and writes");

        if (transfers_completed != 22)
            $fatal(1, "Expected 22 APB completions, saw %0d", transfers_completed);
        $display("PASS: %0d APB transfers checked across four peripherals", transfers_completed);
        $finish;
    end

    initial begin
        #1000;
        $fatal(1, "APB multi-peripheral simulation timeout");
    end
endmodule
