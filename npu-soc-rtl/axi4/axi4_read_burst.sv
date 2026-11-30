`timescale 1ns/1ps

module axi4_read_burst (
    input  logic        aclk,
    input  logic        aresetn,
    input  logic        req_valid_i,
    output logic        req_ready_o,
    input  logic [31:0] req_addr_i,
    input  logic        req_four_beats_i,

    output logic        data_valid_o,
    input  logic        data_ready_i,
    output logic [31:0] data_o,
    output logic        data_last_o,
    output logic        done_o,
    output logic        error_o,

    output logic        m_axi_arvalid,
    input  logic        m_axi_arready,
    output logic        m_axi_arid,
    output logic [31:0] m_axi_araddr,
    output logic [7:0]  m_axi_arlen,
    output logic [2:0]  m_axi_arsize,
    output logic [1:0]  m_axi_arburst,

    input  logic        m_axi_rvalid,
    output logic        m_axi_rready,
    input  logic        m_axi_rid,
    input  logic [31:0] m_axi_rdata,
    input  logic [1:0]  m_axi_rresp,
    input  logic        m_axi_rlast
);
    typedef enum logic [1:0] {IDLE, SEND_AR, RECEIVE_R} state_t;
    state_t state_q;
    logic [31:0] addr_q;
    logic        four_beats_q;
    logic [1:0]  beat_index_q;
    logic        burst_error_q;
    logic [12:0] last_byte_offset;
    logic        request_error;
    logic        expected_last;
    logic        beat_error;

    // Widen the page offset so the carry out of 0xFFF is preserved.
    assign last_byte_offset = {1'b0, req_addr_i[11:0]}
                            + (req_four_beats_i ? 13'd15 : 13'd3);
    assign request_error = (req_addr_i[1:0] != 2'b00) || last_byte_offset[12];
    assign req_ready_o = state_q == IDLE;

    assign m_axi_arvalid = state_q == SEND_AR;
    assign m_axi_arid    = 1'b0;
    assign m_axi_araddr  = addr_q;
    assign m_axi_arlen   = four_beats_q ? 8'd3 : 8'd0;
    assign m_axi_arsize  = 3'd2;  // log2(4 bytes)
    assign m_axi_arburst = 2'b01; // INCR

    // The sink accepts the same beats as the R channel, including error beats.
    // data_last_o is based on the requested length. RLAST is checked separately.
    assign data_valid_o = (state_q == RECEIVE_R) && m_axi_rvalid;
    assign m_axi_rready = (state_q == RECEIVE_R) && data_ready_i;
    assign data_o       = m_axi_rdata;
    assign data_last_o  = expected_last;
    assign expected_last = beat_index_q == (four_beats_q ? 2'd3 : 2'd0);
    assign beat_error = (m_axi_rresp != 2'b00) || m_axi_rid
                     || (m_axi_rlast != expected_last);

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            state_q       <= IDLE;
            addr_q        <= 32'b0;
            four_beats_q  <= 1'b0;
            beat_index_q  <= 2'b0;
            burst_error_q <= 1'b0;
            done_o        <= 1'b0;
            error_o       <= 1'b0;
        end else begin
            done_o  <= 1'b0;
            error_o <= 1'b0;
            case (state_q)
                IDLE: begin
                    if (req_valid_i && req_ready_o) begin
                        if (request_error) begin
                            done_o  <= 1'b1;
                            error_o <= 1'b1;
                        end else begin
                            addr_q        <= req_addr_i;
                            four_beats_q  <= req_four_beats_i;
                            beat_index_q  <= 2'b0;
                            burst_error_q <= 1'b0;
                            state_q       <= SEND_AR;
                        end
                    end
                end
                SEND_AR: begin
                    if (m_axi_arvalid && m_axi_arready)
                        state_q <= RECEIVE_R;
                end
                RECEIVE_R: begin
                    if (m_axi_rvalid && m_axi_rready) begin
                        if (expected_last) begin
                            done_o  <= 1'b1;
                            error_o <= burst_error_q || beat_error;
                            state_q <= IDLE;
                        end else begin
                            beat_index_q  <= beat_index_q + 2'd1;
                            burst_error_q <= burst_error_q || beat_error;
                        end
                    end
                end
                default: state_q <= IDLE;
            endcase
        end
    end
endmodule
