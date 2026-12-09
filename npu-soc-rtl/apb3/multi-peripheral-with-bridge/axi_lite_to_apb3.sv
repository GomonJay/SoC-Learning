`timescale 1ns/1ps

// 将同一时钟域内的 32 位 AXI4-Lite 访问串行转换成 APB3 访问。
module axi_lite_to_apb3 (
    input  logic        aclk,
    input  logic        aresetn,

    // APB3 没有 PPROT，本实验接收 AWPROT 和 ARPROT，但不据此检查权限。
    input  logic [31:0] s_axi_awaddr,
    input  logic [2:0]  s_axi_awprot,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,

    input  logic [31:0] s_axi_araddr,
    input  logic [2:0]  s_axi_arprot,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    output logic        psel,
    output logic        penable,
    output logic        pwrite,
    output logic [31:0] paddr,
    output logic [31:0] pwdata,
    input  logic [31:0] prdata,
    input  logic        pready,
    input  logic        pslverr
);
    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    typedef enum logic [2:0] {
        IDLE, APB_SETUP, APB_ACCESS, WRITE_RESP, READ_RESP
    } state_t;
    state_t state;

    // AW 和 W 可以在不同拍到达，各留一个位置保存已握手的内容。
    logic aw_pending, w_pending, write_pending;
    logic [31:0] awaddr_buffer, wdata_buffer;
    logic [3:0] wstrb_buffer;

    // 写地址和数据到齐后优先发起 APB 传输。只有半笔写时，仍可接收 AR。
    assign write_pending = aw_pending && w_pending;
    assign s_axi_awready = aresetn && (state == IDLE) && !aw_pending;
    assign s_axi_wready  = aresetn && (state == IDLE) && !w_pending;
    assign s_axi_arready = aresetn && (state == IDLE) && !write_pending;
    assign s_axi_bvalid  = (state == WRITE_RESP);
    assign s_axi_rvalid  = (state == READ_RESP);

    // Setup 和 Access 都选中 APB，Access 才拉高 PENABLE。
    assign psel    = (state == APB_SETUP) || (state == APB_ACCESS);
    assign penable = (state == APB_ACCESS);

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            state         <= IDLE;
            aw_pending    <= 1'b0;
            w_pending     <= 1'b0;
            awaddr_buffer <= 32'b0;
            wdata_buffer  <= 32'b0;
            wstrb_buffer  <= 4'b0;
            paddr         <= 32'b0;
            pwdata        <= 32'b0;
            pwrite        <= 1'b0;
            s_axi_bresp   <= OKAY;
            s_axi_rresp   <= OKAY;
            s_axi_rdata   <= 32'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (s_axi_awvalid && s_axi_awready) begin
                        awaddr_buffer <= s_axi_awaddr;
                        aw_pending    <= 1'b1;
                    end
                    if (s_axi_wvalid && s_axi_wready) begin
                        wdata_buffer <= s_axi_wdata;
                        wstrb_buffer <= s_axi_wstrb;
                        w_pending    <= 1'b1;
                    end

                    // 按 32 位字访问。APB3 没有 PSTRB，部分字节写在桥内报错。
                    // 对齐的零掩码写直接返回 OKAY，全掩码写才发给 APB。
                    if (write_pending) begin
                        aw_pending <= 1'b0;
                        w_pending  <= 1'b0;
                        if (awaddr_buffer[1:0] != 2'b00 ||
                            (wstrb_buffer != 4'b0000 && wstrb_buffer != 4'b1111)) begin
                            s_axi_bresp <= SLVERR;
                            state       <= WRITE_RESP;
                        end else if (wstrb_buffer == 4'b0000) begin
                            s_axi_bresp <= OKAY;
                            state       <= WRITE_RESP;
                        end else begin
                            paddr  <= awaddr_buffer;
                            pwdata <= wdata_buffer;
                            pwrite <= 1'b1;
                            state  <= APB_SETUP;
                        end
                    end else if (s_axi_arvalid && s_axi_arready) begin
                        // 合法读锁存地址并进入 Setup。同拍接收的 AW 或 W 继续保留。
                        if (s_axi_araddr[1:0] != 2'b00) begin
                            s_axi_rdata <= 32'b0;
                            s_axi_rresp <= SLVERR;
                            state       <= READ_RESP;
                        end else begin
                            paddr  <= s_axi_araddr;
                            pwdata <= 32'b0;
                            pwrite <= 1'b0;
                            state  <= APB_SETUP;
                        end
                    end
                end

                // 请求字段保持原值。从 Setup 进入 Access 后等 PREADY。
                APB_SETUP: state <= APB_ACCESS;
                APB_ACCESS: begin
                    if (pready) begin
                        if (pwrite) begin
                            s_axi_bresp <= pslverr ? SLVERR : OKAY;
                            state       <= WRITE_RESP;
                        end else begin
                            s_axi_rdata <= pslverr ? 32'b0 : prdata;
                            s_axi_rresp <= pslverr ? SLVERR : OKAY;
                            state       <= READ_RESP;
                        end
                    end
                end

                // APB 已完成。保留 AXI 响应和 VALID，直到上游用 READY 接收。
                WRITE_RESP: if (s_axi_bready) state <= IDLE;
                READ_RESP:  if (s_axi_rready) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
