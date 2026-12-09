`timescale 1ns/1ps

// 32 位 AHB-Lite 寄存器外设。地址相位可与上一笔传输的数据相位重叠。
module ahb_lite_npu_regs (
    input  logic        hclk,
    input  logic        hresetn,
    input  logic        hsel,
    input  logic        hready,
    input  logic [1:0]  htrans,
    input  logic [31:0] haddr,
    input  logic        hwrite,
    input  logic [2:0]  hsize,
    input  logic [2:0]  hburst,
    input  logic [31:0] hwdata,
    output logic        hreadyout,
    output logic        hresp,
    output logic [31:0] hrdata,

    // NPU 侧接口分别承载状态、持续使能、启动脉冲和配置字。
    input  logic        busy_i,
    output logic        enable_o,
    output logic        start_o,
    output logic [31:0] config_o
);
    localparam logic [31:0] CONTROL_ADDR = 32'h0000_0000;
    localparam logic [31:0] STATUS_ADDR  = 32'h0000_0004;
    localparam logic [31:0] CONFIG_ADDR  = 32'h0000_0008;
    localparam logic [1:0]  NONSEQ      = 2'b10;
    localparam logic [2:0]  WORD_SIZE   = 3'b010;
    localparam logic [2:0]  SINGLE      = 3'b000;
    localparam logic [1:0]  CONFIG_WAIT_CYCLES = 2'd2;

    typedef enum logic [1:0] {
        DATA_IDLE, DATA_OKAY, ERROR_FIRST, ERROR_LAST
    } data_state_t;
    data_state_t data_state;
    logic [31:0] data_addr;
    logic        data_write, address_error;
    logic [1:0]  waits_left;

    // 用当前地址相位判定是否支持本笔请求。三个精确地址都按字对齐。
    assign address_error = (htrans != NONSEQ) || (hsize != WORD_SIZE) || (hburst != SINGLE)
                        || ((haddr != CONTROL_ADDR) && (haddr != STATUS_ADDR) && (haddr != CONFIG_ADDR))
                        || ((haddr == STATUS_ADDR) && hwrite);

    // CONFIG 等待时仍返回 OKAY。ERROR 先拉低就绪，再拉高就绪完成传输。
    assign hreadyout = (data_state != ERROR_FIRST) && ((data_state != DATA_OKAY) || (waits_left == 2'd0));
    assign hresp = (data_state == ERROR_FIRST) || (data_state == ERROR_LAST);

    // 读数据由已锁存的地址选择，主设备在数据相位的完成沿采样。
    always_comb begin
        hrdata = 32'b0;
        if (data_state == DATA_OKAY && !data_write) begin
            case (data_addr)
                CONTROL_ADDR: hrdata = {31'b0, enable_o};
                STATUS_ADDR:  hrdata = {31'b0, busy_i};
                CONFIG_ADDR:  hrdata = config_o;
                default:      hrdata = 32'b0;
            endcase
        end
    end

    always_ff @(posedge hclk or negedge hresetn) begin
        if (!hresetn) begin
            data_state <= DATA_IDLE;
            data_addr  <= 32'b0;
            data_write <= 1'b0;
            waits_left <= 2'b0;
            enable_o   <= 1'b0;
            start_o    <= 1'b0;
            config_o   <= 32'b0;
        end else begin
            start_o <= 1'b0;

            // 等待及首拍 ERROR 延长当前数据相位，下一笔地址暂不接收。
            if (data_state == ERROR_FIRST) begin
                data_state <= ERROR_LAST;
            end else if (data_state == DATA_OKAY && waits_left != 2'd0) begin
                waits_left <= waits_left - 2'd1;
            end else if (hready) begin
                // 完成当前的数据相位。HWDATA 属于已锁存的地址，CONTROL bit 1 只产生一拍脉冲。
                if (data_state == DATA_OKAY && data_write) begin
                    case (data_addr)
                        CONTROL_ADDR: begin
                            enable_o <= hwdata[0];
                            start_o  <= hwdata[1];
                        end
                        CONFIG_ADDR: config_o <= hwdata;
                        default: ;
                    endcase
                end

                // 同一上升沿可接收下一笔地址。HTRANS[1] 区分有效传输与 IDLE、BUSY。
                if (hsel && htrans[1]) begin
                    data_addr  <= haddr;
                    data_write <= hwrite;
                    if (address_error) begin
                        data_state <= ERROR_FIRST;
                    end else begin
                        data_state <= DATA_OKAY;
                        waits_left <= (haddr == CONFIG_ADDR) ? CONFIG_WAIT_CYCLES : 2'd0;
                    end
                end else begin
                    data_state <= DATA_IDLE;
                end
            end
        end
    end
endmodule
