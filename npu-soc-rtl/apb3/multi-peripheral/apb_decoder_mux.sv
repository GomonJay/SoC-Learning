`timescale 1ns/1ps

// 按地址选择一个 APB 外设，再把它的响应送回上游。
module apb_decoder_mux #(
    parameter integer NUM_PERIPHERALS = 4
) (
    input  logic                             psel,
    input  logic                             penable,
    input  logic [31:0]                      paddr,
    // 下游片选每路一位，local_paddr 是各外设共用的窗口内地址。
    output logic [NUM_PERIPHERALS-1:0]       psel_targets,
    output logic [31:0]                      local_paddr,
    // 各外设的响应按实例下标排列，向上游输出被选中的一组。
    input  logic [NUM_PERIPHERALS-1:0][31:0] prdata_targets,
    input  logic [NUM_PERIPHERALS-1:0]       pready_targets,
    input  logic [NUM_PERIPHERALS-1:0]       pslverr_targets,
    output logic [31:0]                      prdata,
    output logic                             pready,
    output logic                             pslverr
);
    // 低 12 位是窗口内偏移。例如 0x3008 到外设 D 后是 0x08。
    assign local_paddr = {20'b0, paddr[11:0]};

    // 每路占一个 4 KiB 窗口。比较完整页号，从 Setup 起就给出片选。
    for (genvar i = 0; i < NUM_PERIPHERALS; i++) begin : decode_target
        localparam logic [31:0] TARGET_PAGE = i;
        assign psel_targets[i] = psel && ({12'b0, paddr[31:12]} == TARGET_PAGE);
    end

    // 默认用于未映射地址。进入 Access 就以 PREADY=1、PSLVERR=1 完成。
    always_comb begin
        prdata  = 32'b0;
        pready  = psel && penable;
        pslverr = psel && penable;
        // 命中时转发同一路的读数据、就绪和错误，包括该外设的等待周期。
        for (int i = 0; i < NUM_PERIPHERALS; i++) begin
            if (psel_targets[i]) begin
                prdata  = prdata_targets[i];
                pready  = pready_targets[i];
                pslverr = pslverr_targets[i];
            end
        end
    end
endmodule
