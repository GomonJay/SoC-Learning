`timescale 1ns/1ps

module apb_npu_regs (
    input  logic        pclk,
    input  logic        presetn,
    input  logic        psel,
    input  logic        penable,
    input  logic        pwrite,
    input  logic [31:0] paddr,
    input  logic [31:0] pwdata,
    output logic [31:0] prdata,
    output logic        pready,
    output logic        pslverr,

    input  logic        busy_i,
    output logic        enable_o,
    output logic        start_o,
    output logic [31:0] config_o
);
    localparam logic [31:0] CONTROL_ADDR = 32'h0000_0000;
    localparam logic [31:0] STATUS_ADDR  = 32'h0000_0004;
    localparam logic [31:0] CONFIG_ADDR  = 32'h0000_0008;

    logic setup_phase, access_phase, transfer_done, invalid_access;
    logic control_sel, status_sel, config_sel;
    logic [1:0] waits_left;

    assign setup_phase    = psel && !penable;
    assign access_phase   = psel && penable;
    assign control_sel    = paddr == CONTROL_ADDR;
    assign status_sel     = paddr == STATUS_ADDR;
    assign config_sel     = paddr == CONFIG_ADDR;
    assign pready         = access_phase && (!config_sel || waits_left == 2'd0);
    assign transfer_done  = access_phase && pready;
    assign invalid_access = !(control_sel || status_sel || config_sel) ||
                            (status_sel && pwrite);
    assign pslverr        = transfer_done && invalid_access;

    always_comb begin
        case (paddr)
            CONTROL_ADDR: prdata = {31'b0, enable_o};
            STATUS_ADDR:  prdata = {31'b0, busy_i};
            CONFIG_ADDR:  prdata = config_o;
            default:      prdata = 32'b0;
        endcase
    end

    // Each stalled CONFIG Access edge consumes one wait cycle.
    always_ff @(posedge pclk or negedge presetn) begin
        if (!presetn)
            waits_left <= 2'd0;
        else if (setup_phase && config_sel)
            waits_left <= 2'd2;
        else if (access_phase && config_sel && !pready)
            waits_left <= waits_left - 2'd1;
    end

    always_ff @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            enable_o <= 1'b0;
            start_o  <= 1'b0;
            config_o <= 32'b0;
        end else begin
            start_o <= 1'b0;
            if (transfer_done && pwrite && !pslverr) begin
                if (control_sel) begin
                    enable_o <= pwdata[0];
                    start_o  <= pwdata[1];
                end
                if (config_sel)
                    config_o <= pwdata;
            end
        end
    end
endmodule
