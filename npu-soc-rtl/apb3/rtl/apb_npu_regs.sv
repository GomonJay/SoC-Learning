// 仿真时间单位为 1 ns，精度为 1 ps。
`timescale 1ns/1ps

// 将 APB3 访问转换为 NPU 寄存器读写。
module apb_npu_regs (
    // 在此时钟的上升沿采样 APB 传输、更新寄存器。
    input  logic        pclk,
    // 低有效复位，下降沿触发异步复位。
    input  logic        presetn,
    // 请求方选中本外设时置 1。
    input  logic        psel,
    // 选中时，0 表示 Setup，1 表示 Access。
    input  logic        penable,
    // 1 表示写，0 表示读。
    input  logic        pwrite,
    // 本例收到外设内部的 32 位字节偏移。
    input  logic [31:0] paddr,
    // 写访问携带的 32 位数据。
    input  logic [31:0] pwdata,
    // 读访问完成时返回的 32 位数据。
    output logic [31:0] prdata,
    // 选中且处于 Access 时，1 表示本拍可以完成。
    output logic        pready,
    // 在完成拍为 1 时，表示本次访问以错误结束。
    output logic        pslverr,

    // NPU 提供的忙标志，读 STATUS 时用到。
    input  logic        busy_i,
    // CONTROL[0] 的保存值，送给 NPU。
    output logic        enable_o,
    // CONTROL[1] 写 1 后产生的一拍启动脉冲。
    output logic        start_o,
    // CONFIG 保存的配置值，送给 NPU。
    output logic [31:0] config_o
);
    // 控制寄存器的字节偏移为 0x00。
    localparam logic [31:0] CONTROL_ADDR = 32'h0000_0000;
    // 状态寄存器的字节偏移为 0x04。
    localparam logic [31:0] STATUS_ADDR  = 32'h0000_0004;
    // 配置寄存器的字节偏移为 0x08。
    localparam logic [31:0] CONFIG_ADDR  = 32'h0000_0008;

    // 阶段、完成条件和访问是否合法。
    logic setup_phase, access_phase, transfer_done, invalid_access;
    // 分别表示地址命中三个寄存器。
    logic control_sel, status_sel, config_sel;
    // CONFIG 剩余等待拍数，用到 2、1、0 三个值。
    logic [1:0] waits_left;

    // 选中本外设，且 PENABLE 为 0。
    assign setup_phase    = psel && !penable;
    // 选中本外设，且 PENABLE 为 1。
    assign access_phase   = psel && penable;
    // 完整字节地址等于 0x00 时命中 CONTROL。
    assign control_sel    = paddr == CONTROL_ADDR;
    // 完整字节地址等于 0x04 时命中 STATUS。
    assign status_sel     = paddr == STATUS_ADDR;
    // 完整字节地址等于 0x08 时命中 CONFIG。
    assign config_sel     = paddr == CONFIG_ADDR;
    // Access 中，CONFIG 等计数归零。其他地址可在首拍给出成功或错误响应。
    assign pready         = access_phase && (!config_sel || waits_left == 2'd0);
    // 在上升沿采到此条件为 1 时，传输完成。
    assign transfer_done  = access_phase && pready;
    // 地址未命中任何寄存器，或向只读 STATUS 发起写入，均判为非法访问。
    assign invalid_access = !(control_sel || status_sel || config_sel) || (status_sel && pwrite);
    // 在非法访问的完成拍报告错误。
    assign pslverr        = transfer_done && invalid_access;

    // 组合读数据路径。请求方在读完成沿采样 PRDATA。
    always_comb begin
        // 根据当前地址选择读回的数据。
        case (paddr)
            // bit 0 为使能，启动位和其余位读回 0。
            CONTROL_ADDR: prdata = {31'b0, enable_o};
            // bit 0 直接反映当前的忙标志。
            STATUS_ADDR:  prdata = {31'b0, busy_i};
            // 返回已经保存的完整配置字。
            CONFIG_ADDR:  prdata = config_o;
            // 本例为其他地址提供确定的默认读数据。
            default:      prdata = 32'b0;
        endcase
    end

    // CONFIG 的读和写共用倒计数。最后一个等待沿过后，PREADY 才随计数归零拉高。
    // 计数在时钟上升沿更新，复位时异步清零。
    always_ff @(posedge pclk or negedge presetn) begin
        // 复位分支优先。
        if (!presetn)
            // 2'd0 表示用 2 位表示十进制的 0。
            waits_left <= 2'd0;
        // CONFIG 的 Setup 沿开始准备本次传输。
        else if (setup_phase && config_sel)
            // 装入两个等待周期。
            waits_left <= 2'd2;
        // 每个 PREADY 为 0 的 CONFIG Access 沿消耗一拍。
        else if (access_phase && config_sel && !pready)
            // 减到 0 后，组合逻辑使下一上升沿可以完成传输。
            waits_left <= waits_left - 2'd1;
    end

    // 上升沿提交合法写入，复位时恢复初值。
    always_ff @(posedge pclk or negedge presetn) begin
        // 低电平复位时清除以下三个输出。
        if (!presetn) begin
            // NPU 使能初值为 0。
            enable_o <= 1'b0;
            // 启动脉冲初值为 0。
            start_o  <= 1'b0;
            // 32 位配置初值为全 0。
            config_o <= 32'b0;
        // 复位释放后进入普通运行。
        end else begin
            // 每拍默认清零。下面合法写 CONTROL 时可覆盖此值。
            start_o <= 1'b0;
            // 完成、写方向且无错误时才提交。
            if (transfer_done && pwrite && !pslverr) begin
                // CONTROL 的两个低位分别控制使能和启动。
                if (control_sel) begin
                    // 保存使能位，直到下次写 CONTROL 或复位。
                    enable_o <= pwdata[0];
                    // 写 1 产生脉冲，下一拍按默认值清零。
                    start_o  <= pwdata[1];
                end
                // CONFIG 在本次写的完成沿更新。
                if (config_sel)
                    // 保存完整的 32 位写数据。
                    config_o <= pwdata;
            end
        end
    end
endmodule
