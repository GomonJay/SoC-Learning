`timescale 1ns/1ps

module axi4lite_npu_regs (
    input  logic        aclk,
    input  logic        aresetn,

    input  logic [31:0] awaddr,
    input  logic [2:0]  awprot,
    input  logic        awvalid,
    output logic        awready,

    input  logic [31:0] wdata,
    input  logic [3:0]  wstrb,
    input  logic        wvalid,
    output logic        wready,

    output logic [1:0]  bresp,
    output logic        bvalid,
    input  logic        bready,

    input  logic [31:0] araddr,
    input  logic [2:0]  arprot,
    input  logic        arvalid,
    output logic        arready,

    output logic [31:0] rdata,
    output logic [1:0]  rresp,
    output logic        rvalid,
    input  logic        rready,

    input  logic        busy_i,
    output logic        enable_o,
    output logic        start_o,
    output logic [31:0] config_o
);
    localparam logic [31:0] CONTROL_ADDR = 32'h0000_0000;
    localparam logic [31:0] STATUS_ADDR  = 32'h0000_0004;
    localparam logic [31:0] CONFIG_ADDR  = 32'h0000_0008;
    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    logic aw_pending, w_pending, write_commit;
    logic [31:0] saved_awaddr, saved_wdata;
    logic [3:0] saved_wstrb;

    // This local register block implements one access policy for every AWPROT/ARPROT.
    assign awready      = !aw_pending && !bvalid;
    assign wready       = !w_pending && !bvalid;
    assign write_commit = aw_pending && w_pending;
    assign arready      = !rvalid;

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            aw_pending   <= 1'b0;
            w_pending    <= 1'b0;
            saved_awaddr <= 32'b0;
            saved_wdata  <= 32'b0;
            saved_wstrb  <= 4'b0;
            bvalid       <= 1'b0;
            bresp        <= OKAY;
            enable_o     <= 1'b0;
            start_o      <= 1'b0;
            config_o     <= 32'b0;
        end else begin
            start_o <= 1'b0;

            if (awvalid && awready) begin
                aw_pending   <= 1'b1;
                saved_awaddr <= awaddr;
            end
            if (wvalid && wready) begin
                w_pending   <= 1'b1;
                saved_wdata <= wdata;
                saved_wstrb <= wstrb;
            end

            if (bvalid && bready)
                bvalid <= 1'b0;

            // Consume the captured address and data together exactly once.
            if (write_commit) begin
                aw_pending <= 1'b0;
                w_pending  <= 1'b0;
                bvalid     <= 1'b1;
                bresp      <= OKAY;
                case (saved_awaddr)
                    CONTROL_ADDR: begin
                        if (saved_wstrb[0]) begin
                            enable_o <= saved_wdata[0];
                            start_o  <= saved_wdata[1];
                        end
                    end
                    CONFIG_ADDR: begin
                        for (int byte_index = 0; byte_index < 4; byte_index++)
                            if (saved_wstrb[byte_index])
                                config_o[8*byte_index +: 8] <= saved_wdata[8*byte_index +: 8];
                    end
                    default: bresp <= SLVERR;
                endcase
            end
        end
    end

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            rvalid <= 1'b0;
            rdata  <= 32'b0;
            rresp  <= OKAY;
        end else begin
            if (rvalid && rready)
                rvalid <= 1'b0;

            // Read the pre-edge register values, including on a simultaneous write.
            if (arvalid && arready) begin
                rvalid <= 1'b1;
                rresp  <= OKAY;
                case (araddr)
                    CONTROL_ADDR: rdata <= {31'b0, enable_o};
                    STATUS_ADDR:  rdata <= {31'b0, busy_i};
                    CONFIG_ADDR:  rdata <= config_o;
                    default: begin
                        rdata <= 32'b0;
                        rresp <= SLVERR;
                    end
                endcase
            end
        end
    end
endmodule
