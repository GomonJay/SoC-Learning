`timescale 1ns/1ps

module tb_axi4_read_burst;
    logic        aclk = 1'b0;
    logic        aresetn = 1'b0;
    logic        req_valid_i = 1'b0;
    logic        req_ready_o;
    logic [31:0] req_addr_i = 32'b0;
    logic        req_four_beats_i = 1'b0;
    logic        data_valid_o;
    logic        data_ready_i = 1'b0;
    logic [31:0] data_o;
    logic        data_last_o;
    logic        done_o;
    logic        error_o;
    logic        m_axi_arvalid;
    logic        m_axi_arready = 1'b0;
    logic        m_axi_arid;
    logic [31:0] m_axi_araddr;
    logic [7:0]  m_axi_arlen;
    logic [2:0]  m_axi_arsize;
    logic [1:0]  m_axi_arburst;
    logic        m_axi_rvalid = 1'b0;
    logic        m_axi_rready;
    logic        m_axi_rid = 1'b0;
    logic [31:0] m_axi_rdata = 32'b0;
    logic [1:0]  m_axi_rresp = 2'b0;
    logic        m_axi_rlast = 1'b0;

    axi4_read_burst dut (.*);
    always #5 aclk = ~aclk;

    function automatic logic [31:0] memory_word(input logic [31:0] addr);
        return 32'hC0DE_0000 ^ addr;
    endfunction

    task automatic run_burst(
        input string label,
        input logic [31:0] addr,
        input bit four_beats,
        input bit exercise_stalls,
        input int error_beat,
        input int wrong_last_beat
    );
        int beats;
        int model_beats;
        int stall_cycles;
        logic [31:0] model_addr;
        logic expected_error;

        beats = four_beats ? 4 : 1;
        expected_error = (error_beat >= 0) || (wrong_last_beat >= 0);
        @(negedge aclk);
        req_valid_i      = 1'b1;
        req_addr_i       = addr;
        req_four_beats_i = four_beats;
        @(posedge aclk);
        if (req_ready_o !== 1'b1)
            $fatal(1, "%s: requester was not accepted", label);

        @(negedge aclk);
        req_valid_i      = 1'b0;
        req_addr_i       = ~addr;       // AR must use the saved request.
        req_four_beats_i = !four_beats;
        m_axi_arready    = !exercise_stalls;

        for (int cycle = 0; cycle < (exercise_stalls ? 3 : 1); cycle++) begin
            @(posedge aclk);
            if (m_axi_arvalid !== 1'b1 || m_axi_arid !== 1'b0 ||
                m_axi_araddr !== addr || m_axi_arlen !== (four_beats ? 8'd3 : 8'd0) ||
                m_axi_arsize !== 3'd2 || m_axi_arburst !== 2'b01 ||
                req_ready_o !== 1'b0 || done_o !== 1'b0)
                $fatal(1, "%s: AR payload, stability, or busy indication failed", label);
            if (m_axi_arready) begin
                model_addr  = m_axi_araddr;
                model_beats = int'(m_axi_arlen) + 1;
            end
            if (exercise_stalls && cycle < 2) begin
                @(negedge aclk);
                m_axi_arready = (cycle == 1);
            end
        end

        // Generate memory data from accepted AR and check against requested order.
        for (int beat = 0; beat < model_beats; beat++) begin
            @(negedge aclk);
            m_axi_arready = 1'b0;
            m_axi_rvalid = 1'b1;
            m_axi_rdata  = memory_word(model_addr + 4 * beat);
            m_axi_rresp  = (beat == error_beat) ? 2'b10 : 2'b00;
            m_axi_rlast  = (beat == model_beats - 1) ^ (beat == wrong_last_beat);
            stall_cycles = (exercise_stalls && beat >= 2) ? 2 : 0;
            data_ready_i = (stall_cycles == 0);
            for (int cycle = 0; cycle <= stall_cycles; cycle++) begin
                @(posedge aclk);
                if (data_valid_o !== 1'b1 || data_o !== memory_word(addr + 4 * beat) ||
                    data_last_o !== (beat == beats - 1) ||
                    m_axi_rready !== (cycle == stall_cycles) || req_ready_o !== 1'b0 ||
                    m_axi_arvalid !== 1'b0)
                    $fatal(1, "%s: beat %0d cycle %0d failed", label, beat + 1, cycle);

                // The bus is checked at the sampling edge; completion updates after it.
                #1;
                if (beat == beats - 1 && cycle == stall_cycles) begin
                    if (done_o !== 1'b1 || error_o !== expected_error)
                        $fatal(1, "%s: incorrect final response", label);
                end else if (done_o !== 1'b0 || error_o !== 1'b0) begin
                    $fatal(1, "%s: completed before accepting the last beat", label);
                end
                if (cycle < stall_cycles) begin
                    @(negedge aclk);
                    data_ready_i = (cycle == stall_cycles - 1);
                end
            end
        end

        @(negedge aclk);
        m_axi_rvalid = 1'b0;
        m_axi_rlast  = 1'b0;
        m_axi_rresp  = 2'b00;
        data_ready_i = 1'b0;
        @(posedge aclk);
        #1;
        if (done_o !== 1'b0 || error_o !== 1'b0 || req_ready_o !== 1'b1 ||
            data_valid_o !== 1'b0)
            $fatal(1, "%s: completion pulse or return to idle failed", label);
        $display("CASE: %s", label);
    endtask

    task automatic reject_request(input string label, input logic [31:0] addr);
        @(negedge aclk);
        req_valid_i      = 1'b1;
        req_addr_i       = addr;
        req_four_beats_i = 1'b1;
        @(posedge aclk);
        if (req_ready_o !== 1'b1)
            $fatal(1, "%s: invalid request must still handshake locally", label);
        #1;
        if (m_axi_arvalid !== 1'b0 || done_o !== 1'b1 || error_o !== 1'b1)
            $fatal(1, "%s: invalid request reached AR or response was missing", label);
        @(negedge aclk);
        req_valid_i = 1'b0;
        repeat (2) begin
            @(posedge aclk);
            #1;
            if (m_axi_arvalid !== 1'b0 || done_o !== 1'b0 || error_o !== 1'b0)
                $fatal(1, "%s: rejected request continued after completion", label);
        end
        $display("CASE: %s", label);
    endtask

    initial begin
        $dumpfile("axi4.vcd");
        $dumpvars(0, tb_axi4_read_burst);
        repeat (2) @(negedge aclk);
        if (req_ready_o !== 1'b1 || m_axi_arvalid !== 1'b0 ||
            m_axi_rready !== 1'b0 || data_valid_o !== 1'b0 ||
            done_o !== 1'b0 || error_o !== 1'b0)
            $fatal(1, "incorrect outputs while reset is active");
        aresetn = 1'b1;

        run_burst("one beat, ending at 4 KiB boundary", 32'h0000_0FFC, 0, 0, -1, -1);
        run_burst("four beats at 0x0FF0 with AR delay and R backpressure",
                  32'h0000_0FF0, 1, 1, -1, -1);
        reject_request("four beats at 0x0FF4 cross 4 KiB boundary", 32'h0000_0FF4);
        reject_request("unaligned local address", 32'h0000_0102);
        run_burst("mid-burst SLVERR, remaining beats drained", 32'h0000_0100, 1, 0, 1, -1);
        run_burst("last-beat SLVERR reported on completion", 32'h0000_0200, 1, 0, 3, -1);
        run_burst("unexpected early RLAST detected", 32'h0000_0300, 1, 0, -1, 0);
        run_burst("missing final RLAST detected", 32'h0000_0400, 0, 0, -1, 0);
        $display("PASS: all AXI4 read burst checks");
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "simulation timeout");
    end
endmodule
