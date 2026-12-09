`timescale 1ns/1ps

// 四外设顶层。上游使用一套 APB 接口，下游复用四份 NPU 寄存器块。
module apb_four_peripherals (
    input  logic              pclk,
    input  logic              presetn,
    input  logic              psel,
    input  logic              penable,
    input  logic              pwrite,
    input  logic [31:0]       paddr,
    input  logic [31:0]       pwdata,
    output logic [31:0]       prdata,
    output logic              pready,
    output logic              pslverr,

    // 下标 0～3 对应 A～D，config_o[i] 是第 i 路的 32 位配置。
    input  logic [3:0]        busy_i,
    output logic [3:0]        enable_o,
    output logic [3:0]        start_o,
    output logic [3:0][31:0]  config_o
);
    localparam int NUM_PERIPHERALS = 4;

    // 下游片选和各路响应使用相同下标，方便按路连接。
    logic [NUM_PERIPHERALS-1:0] psel_targets, pready_targets, pslverr_targets;
    logic [NUM_PERIPHERALS-1:0][31:0] prdata_targets;
    logic [31:0] local_paddr;

    // fabric 根据上游地址生成片选和本地偏移，并把选中外设的响应送回上游。
    apb_decoder_mux #(.NUM_PERIPHERALS(NUM_PERIPHERALS)) fabric (
        .psel, .penable, .paddr, .psel_targets, .local_paddr,
        .prdata_targets, .pready_targets, .pslverr_targets,
        .prdata, .pready, .pslverr
    );

    // generate 展开四个独立实例。时钟和请求信号共用，每路由自己的 PSEL 选通。
    // 各实例独立保存使能和配置，忙标志和启动脉冲也各走一路。
    for (genvar i = 0; i < NUM_PERIPHERALS; i++) begin : peripheral_bank
        apb_npu_regs peripheral (
            .pclk, .presetn, .psel(psel_targets[i]), .penable, .pwrite,
            .paddr(local_paddr), .pwdata,
            .prdata(prdata_targets[i]), .pready(pready_targets[i]), .pslverr(pslverr_targets[i]),
            .busy_i(busy_i[i]), .enable_o(enable_o[i]),
            .start_o(start_o[i]), .config_o(config_o[i])
        );
    end
endmodule
