`timescale 1ns/1ps

module tb_axi_lite_apb_four_peripherals;
    localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10;
    localparam logic [31:0] A_CONTROL = 32'h0000, B_CONTROL = 32'h1000;
    localparam logic [31:0] B_STATUS = 32'h1004;
    localparam logic [31:0] A_CONFIG = 32'h0008, B_CONFIG = 32'h1008;
    localparam logic [31:0] C_CONFIG = 32'h2008, D_CONFIG = 32'h3008;
    localparam logic [31:0] A_VALUE = 32'h1122_3344, B_VALUE = 32'h5566_7788;
    localparam logic [31:0] C_VALUE = 32'h99AA_BBCC, D_VALUE = 32'hDDEE_FF00;

    logic aclk = 1'b0;
    logic aresetn = 1'b0;
    logic [31:0] s_axi_awaddr = '0, s_axi_wdata = '0, s_axi_araddr = '0;
    logic [2:0] s_axi_awprot = '0, s_axi_arprot = '0;
    logic [3:0] s_axi_wstrb = '0;
    logic s_axi_awvalid = 1'b0, s_axi_wvalid = 1'b0, s_axi_arvalid = 1'b0;
    logic s_axi_bready = 1'b0, s_axi_rready = 1'b0;
    logic s_axi_awready, s_axi_wready, s_axi_arready, s_axi_bvalid, s_axi_rvalid;
    logic [1:0] s_axi_bresp, s_axi_rresp;
    logic [31:0] s_axi_rdata;

    logic [3:0] busy_i = 4'b0010;
    logic [3:0] enable_o, start_o;
    logic [3:0][31:0] config_o;

    int apb_count = 0, axi_write_count = 0, axi_read_count = 0, a_start_count = 0;
    bit pending_apb = 0;
    int wait_cycles;
    logic [64:0] setup_request;
    logic [3:0] expected_select;

    axi_lite_apb_four_peripherals dut (.*);

    always #5 aclk = ~aclk;

    // 从 Setup 记下地址、方向和写数据，逐拍检查 Access，包括等待阶段。
    always @(posedge aclk) begin
        if (!aresetn) begin
            pending_apb = 0;
        end else begin
            if (s_axi_bvalid && s_axi_bready)
                axi_write_count++;
            if (s_axi_rvalid && s_axi_rready)
                axi_read_count++;

            if (start_o[3:1] !== 3'b000)
                $fatal(1, "Only peripheral A may start in this test");
            if (start_o[0] === 1'b1)
                a_start_count++;

            expected_select = dut.paddr < 32'h0000_4000
                            ? (4'b0001 << dut.paddr[13:12]) : 4'b0000;
            if (dut.psel === 1'b0) begin
                if (pending_apb || dut.penable !== 1'b0 ||
                    dut.peripherals.psel_targets !== 4'b0000)
                    $fatal(1, "APB deselected before completion or invalid idle signals");
            end else begin
                if (dut.peripherals.psel_targets !== expected_select)
                    $fatal(1, "Wrong APB select for %h", dut.paddr);
                if (expected_select != 0 && dut.peripherals.local_paddr !== {20'b0, dut.paddr[11:0]})
                    $fatal(1, "Wrong local APB offset for %h", dut.paddr);

                if (dut.penable === 1'b0) begin
                    if (pending_apb || {dut.pready, dut.pslverr} !== 2'b00)
                        $fatal(1, "Invalid APB Setup");
                    pending_apb = 1;
                    wait_cycles = 0;
                    setup_request = {dut.pwrite, dut.paddr, dut.pwdata};
                end else begin
                    if (dut.penable !== 1'b1 || !pending_apb ||
                        setup_request !== {dut.pwrite, dut.paddr, dut.pwdata})
                        $fatal(1, "Access without Setup or APB request changed");
                    if (dut.pready === 1'b0) begin
                        if (dut.pslverr !== 1'b0)
                            $fatal(1, "APB reported an error in a wait cycle");
                        wait_cycles++;
                    end else begin
                        if (dut.pready !== 1'b1 ||
                            wait_cycles != ((expected_select != 0 && dut.paddr[11:0] == 12'h008) ? 2 : 0))
                            $fatal(1, "Unexpected APB wait count for %h: %0d", dut.paddr, wait_cycles);
                        pending_apb = 0;
                        apb_count++;
                    end
                end
            end
        end
    end

    task automatic reset_bridge;
        @(negedge aclk);
        aresetn = 1'b0;
        repeat (2) @(negedge aclk);
        aresetn = 1'b1;
    endtask

    // 三个 AXI 请求通道各自握手。下降沿驱动数据，上升沿确认接受。
    task automatic send_aw(input logic [31:0] addr, input int delay_cycles = 0);
        @(negedge aclk);
        repeat (delay_cycles) @(negedge aclk);
        s_axi_awaddr = addr;
        s_axi_awvalid = 1'b1;
        do @(posedge aclk); while (s_axi_awready !== 1'b1);
        @(negedge aclk);
        s_axi_awvalid = 1'b0;
        s_axi_awaddr = '0;
    endtask

    task automatic send_w(input logic [31:0] data, input logic [3:0] strobes,
                          input int delay_cycles = 0);
        @(negedge aclk);
        repeat (delay_cycles) @(negedge aclk);
        s_axi_wdata = data;
        s_axi_wstrb = strobes;
        s_axi_wvalid = 1'b1;
        do @(posedge aclk); while (s_axi_wready !== 1'b1);
        @(negedge aclk);
        s_axi_wvalid = 1'b0;
        s_axi_wdata = '0;
        s_axi_wstrb = '0;
    endtask

    task automatic send_ar(input logic [31:0] addr);
        @(negedge aclk);
        s_axi_araddr = addr;
        s_axi_arvalid = 1'b1;
        do @(posedge aclk); while (s_axi_arready !== 1'b1);
        @(negedge aclk);
        s_axi_arvalid = 1'b0;
        s_axi_araddr = '0;
    endtask

    // 先保持 READY 为 0，再允许主设备取走响应，检查 VALID 和响应内容是否保持。
    task automatic receive_b(input logic [1:0] response, input int stall_cycles = 0);
        do @(posedge aclk); while (s_axi_bvalid !== 1'b1);
        repeat (stall_cycles) begin
            if ({s_axi_bvalid, s_axi_bresp} !== {1'b1, response})
                $fatal(1, "B response changed during backpressure");
            @(posedge aclk);
        end
        @(negedge aclk);
        s_axi_bready = 1'b1;
        @(posedge aclk);
        if ({s_axi_bvalid, s_axi_bresp} !== {1'b1, response})
            $fatal(1, "Expected B response %b, got VALID=%b BRESP=%b",
                   response, s_axi_bvalid, s_axi_bresp);
        @(negedge aclk);
        s_axi_bready = 1'b0;
    endtask

    task automatic receive_r(input logic [1:0] response, input logic [31:0] data,
                             input int stall_cycles = 0);
        do @(posedge aclk); while (s_axi_rvalid !== 1'b1);
        repeat (stall_cycles) begin
            if ({s_axi_rvalid, s_axi_rresp, s_axi_rdata} !== {1'b1, response, data})
                $fatal(1, "R response changed during backpressure");
            @(posedge aclk);
        end
        @(negedge aclk);
        s_axi_rready = 1'b1;
        @(posedge aclk);
        if ({s_axi_rvalid, s_axi_rresp, s_axi_rdata} !== {1'b1, response, data})
            $fatal(1, "Expected R response %b/%h, got VALID=%b RRESP=%b RDATA=%h",
                   response, data, s_axi_rvalid, s_axi_rresp, s_axi_rdata);
        @(negedge aclk);
        s_axi_rready = 1'b0;
    endtask

    task automatic write_word(input logic [31:0] addr, input logic [31:0] data,
                              input logic [3:0] strobes, input logic [1:0] response,
                              input int aw_delay = 0, input int w_delay = 0,
                              input int stall_cycles = 0);
        fork
            send_aw(addr, aw_delay);
            send_w(data, strobes, w_delay);
        join
        receive_b(response, stall_cycles);
    endtask

    task automatic read_word(input logic [31:0] addr, input logic [1:0] response,
                             input logic [31:0] data, input int stall_cycles = 0);
        send_ar(addr);
        receive_r(response, data, stall_cycles);
    endtask

    initial begin
        int apb_before;

        // 先复位清除孤立的 AW，再用 W 先到、AW 后到的顺序写 A。
        reset_bridge();
        send_aw(D_CONFIG);
        reset_bridge();
        send_w(A_VALUE, 4'hF);
        repeat (3) @(negedge aclk);
        if (apb_count != 0 || dut.psel !== 1'b0 || s_axi_bvalid !== 1'b0)
            $fatal(1, "A write address survived reset");
        send_aw(A_CONFIG);
        receive_b(OKAY, 3);

        // AW 先到、AW/W 同拍，以及等待 W 时先服务一笔读。
        write_word(B_CONFIG, B_VALUE, 4'hF, OKAY, 0, 3);
        write_word(C_CONFIG, C_VALUE, 4'hF, OKAY);
        send_aw(D_CONFIG);
        read_word(B_STATUS, OKAY, 32'h1, 3);
        send_w(D_VALUE, 4'hF);
        receive_b(OKAY);

        // AW/W/AR 同拍进入空闲桥。先读旧值，已收下的写请求随后更新 A。
        fork
            send_aw(A_CONTROL);
            send_w(32'h3, 4'hF);
            send_ar(A_CONTROL);
        join
        receive_r(OKAY, 32'h0);
        receive_b(OKAY);
        read_word(A_CONTROL, OKAY, 32'h1);

        read_word(A_CONFIG, OKAY, A_VALUE);
        read_word(B_CONFIG, OKAY, B_VALUE);
        read_word(C_CONFIG, OKAY, C_VALUE);
        read_word(D_CONFIG, OKAY, D_VALUE);

        // 区分下游报错和桥内检查。所有桥内处理都不应发出 APB 传输。
        write_word(B_STATUS, 32'hFFFF_FFFF, 4'hF, SLVERR);
        read_word(32'h0000_4000, SLVERR, 32'h0);
        apb_before = apb_count;
        write_word(B_CONFIG, 32'hFFFF_FFFF, 4'b0001, SLVERR);
        write_word(B_CONTROL, 32'h3, 4'h0, OKAY);
        write_word(D_CONFIG + 32'd1, 32'h0, 4'hF, SLVERR);
        read_word(A_CONFIG + 32'd1, SLVERR, 32'h0);
        if (apb_count != apb_before || dut.psel !== 1'b0)
            $fatal(1, "A locally handled transfer reached APB");

        if (config_o !== {D_VALUE, C_VALUE, B_VALUE, A_VALUE} ||
            enable_o !== 4'b0001 || a_start_count != 1)
            $fatal(1, "Unexpected final peripheral state");
        if (axi_write_count != 9 || axi_read_count != 9 || apb_count != 14)
            $fatal(1, "Wrong transaction counts: AXI writes=%0d reads=%0d APB=%0d",
                   axi_write_count, axi_read_count, apb_count);
        $display("PASS: %0d AXI writes, %0d AXI reads, %0d downstream APB transfers",
                 axi_write_count, axi_read_count, apb_count);
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "AXI4-Lite to APB3 lab timed out");
    end
endmodule
