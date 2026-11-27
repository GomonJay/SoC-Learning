`timescale 1ns/1ps

module tb_axis_elastic_buffer;
    logic        aclk = 1'b0;
    logic        aresetn = 1'b0;
    logic [31:0] s_axis_tdata = 32'b0;
    logic [3:0]  s_axis_tkeep = 4'b0;
    logic        s_axis_tlast = 1'b0;
    logic        s_axis_tvalid = 1'b0;
    logic        s_axis_tready;
    logic [31:0] m_axis_tdata;
    logic [3:0]  m_axis_tkeep;
    logic        m_axis_tlast;
    logic        m_axis_tvalid;
    logic        m_axis_tready = 1'b0;

    // Store only accepted input beats. Compare the old head before appending
    // any replacement beat on the same edge.
    logic [36:0] expected [0:15];
    logic [36:0] stalled_payload;
    logic        previous_stall = 1'b0;
    int          accepted = 0;
    int          delivered = 0;
    int          turnovers = 0;
    int          tail_stalls = 0;
    int          packet_count = 0;
    int          packet_bytes = 0;
    int          bytes_per_packet [0:3];

    axis_elastic_buffer dut (.*);

    always #5 aclk = ~aclk;

    wire input_fire  = s_axis_tvalid && s_axis_tready;
    wire output_fire = m_axis_tvalid && m_axis_tready;

    always @(posedge aclk) begin
        if (aresetn) begin
            if (previous_stall &&
                ({m_axis_tvalid, m_axis_tdata, m_axis_tkeep, m_axis_tlast}
                    !== {1'b1, stalled_payload}))
                $fatal(1, "Output valid or payload changed across a stall at %0t", $time);

            previous_stall = m_axis_tvalid && !m_axis_tready;
            if (previous_stall) begin
                if (s_axis_tready !== 1'b0)
                    $fatal(1, "Full and stalled output did not backpressure input at %0t", $time);
                stalled_payload = {m_axis_tdata, m_axis_tkeep, m_axis_tlast};
                if (m_axis_tlast)
                    tail_stalls++;
            end

            if (output_fire) begin
                if (delivered >= accepted)
                    $fatal(1, "Output had no matching accepted input at %0t", $time);
                if ({m_axis_tdata, m_axis_tkeep, m_axis_tlast} !== expected[delivered])
                    $fatal(1, "Beat %0d mismatch at %0t: got %h expected %h",
                           delivered, $time, {m_axis_tdata, m_axis_tkeep, m_axis_tlast},
                           expected[delivered]);
                delivered++;
                packet_bytes += $countones(m_axis_tkeep);
                if (m_axis_tlast) begin
                    if (packet_count >= $size(bytes_per_packet))
                        $fatal(1, "Unexpected packet at %0t", $time);
                    bytes_per_packet[packet_count] = packet_bytes;
                    packet_count++;
                    packet_bytes = 0;
                end
            end

            if (input_fire) begin
                if (accepted >= $size(expected))
                    $fatal(1, "Scoreboard overflow at %0t", $time);
                expected[accepted] = {s_axis_tdata, s_axis_tkeep, s_axis_tlast};
                accepted++;
            end

            if (input_fire && output_fire)
                turnovers++;
        end
    end

    task automatic drive_cycle (
        input logic        valid,
        input logic [31:0] data,
        input logic [3:0]  keep,
        input logic        last,
        input logic        ready
    );
        @(negedge aclk);
        s_axis_tvalid = valid;
        s_axis_tdata  = data;
        s_axis_tkeep  = keep;
        s_axis_tlast  = last;
        m_axis_tready = ready;
        @(posedge aclk);
        // Read monitor counters after the sampling edge.
        #1;
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("axis.vcd");
        $dumpvars(0, tb_axis_elastic_buffer);

        repeat (2) @(posedge aclk);
        #1;
        if (m_axis_tvalid !== 1'b0)
            $fatal(1, "Reset did not empty the buffer");
        @(negedge aclk);
        aresetn = 1'b1;
        $display("CASE: reset starts empty");

        // Two back-to-back 8-byte packets with continuous source and sink.
        drive_cycle(1, 32'h04030201, 4'hf, 0, 1);
        drive_cycle(1, 32'h08070605, 4'hf, 1, 1);
        drive_cycle(1, 32'h0c0b0a09, 4'hf, 0, 1);
        drive_cycle(1, 32'h100f0e0d, 4'hf, 1, 1);
        drive_cycle(0, 0, 0, 0, 1);
        drive_cycle(0, 0, 0, 0, 1);
        if (accepted != 4 || delivered != 4 || turnovers != 3 ||
            packet_count != 2 || bytes_per_packet[0] != 8 || bytes_per_packet[1] != 8)
            $fatal(1, "Continuous transfer did not sustain full-rate turnover");
        $display("CASE: full rate, four output beats and three simultaneous accepts/deliveries");

        // A source bubble and a 10-byte packet whose partial tail is stalled.
        // The following packet is offered while stalled and held until accepted.
        drive_cycle(1, 32'h14131211, 4'hf, 0, 1);
        drive_cycle(0, 0, 0, 0, 1);
        drive_cycle(1, 32'h18171615, 4'hf, 0, 1);
        drive_cycle(1, 32'h00001a19, 4'h3, 1, 1);
        drive_cycle(1, 32'h24232221, 4'hf, 1, 0);
        drive_cycle(1, 32'h24232221, 4'hf, 1, 0);
        drive_cycle(1, 32'h24232221, 4'hf, 1, 1);
        drive_cycle(0, 0, 0, 0, 1);
        drive_cycle(0, 0, 0, 0, 1);
        if (accepted != 8 || delivered != 8 || turnovers != 5 || tail_stalls != 2 ||
            packet_count != 4 || bytes_per_packet[2] != 10 || bytes_per_packet[3] != 4 ||
            packet_bytes != 0 || m_axis_tvalid !== 1'b0)
            $fatal(1, "Source bubble or tail-stall counts did not match");

        $display("CASE: 10-byte packet tail held for two stalled edges; 4-byte next packet passed");
        $display("PASS: 8 AXI4-Stream beats across 4 packets");
        $finish;
    end

    initial begin
        #1000;
        $fatal(1, "Global simulation timeout");
    end
endmodule
