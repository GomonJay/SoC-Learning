`timescale 1ns/1ps

// AXI4-Lite 是实验顶层的外部接口，桥和四外设之间使用 APB3。
module axi_lite_apb_four_peripherals (
    input  logic              aclk,
    input  logic              aresetn,

    input  logic [31:0]       s_axi_awaddr,
    input  logic [2:0]        s_axi_awprot,
    input  logic              s_axi_awvalid,
    output logic              s_axi_awready,
    input  logic [31:0]       s_axi_wdata,
    input  logic [3:0]        s_axi_wstrb,
    input  logic              s_axi_wvalid,
    output logic              s_axi_wready,
    output logic [1:0]        s_axi_bresp,
    output logic              s_axi_bvalid,
    input  logic              s_axi_bready,

    input  logic [31:0]       s_axi_araddr,
    input  logic [2:0]        s_axi_arprot,
    input  logic              s_axi_arvalid,
    output logic              s_axi_arready,
    output logic [31:0]       s_axi_rdata,
    output logic [1:0]        s_axi_rresp,
    output logic              s_axi_rvalid,
    input  logic              s_axi_rready,

    // 四路 NPU 接口，下标 0～3 对应外设 A～D。
    input  logic [3:0]        busy_i,
    output logic [3:0]        enable_o,
    output logic [3:0]        start_o,
    output logic [3:0][31:0]  config_o
);
    // 这里是一套上游 APB 总线，下面的四外设模块再把它分到各路。
    logic psel, penable, pwrite, pready, pslverr;
    logic [31:0] paddr, pwdata, prdata;

    axi_lite_to_apb3 bridge (
        .aclk, .aresetn,
        .s_axi_awaddr, .s_axi_awprot, .s_axi_awvalid, .s_axi_awready,
        .s_axi_wdata, .s_axi_wstrb, .s_axi_wvalid, .s_axi_wready,
        .s_axi_bresp, .s_axi_bvalid, .s_axi_bready,
        .s_axi_araddr, .s_axi_arprot, .s_axi_arvalid, .s_axi_arready,
        .s_axi_rdata, .s_axi_rresp, .s_axi_rvalid, .s_axi_rready,
        .psel, .penable, .pwrite, .paddr, .pwdata, .prdata, .pready, .pslverr
    );

    // APB 和 AXI 共用时钟及复位，原来的译码和四路寄存器直接复用。
    apb_four_peripherals peripherals (
        .pclk(aclk), .presetn(aresetn),
        .psel, .penable, .pwrite, .paddr, .pwdata, .prdata, .pready, .pslverr,
        .busy_i, .enable_o, .start_o, .config_o
    );
endmodule
