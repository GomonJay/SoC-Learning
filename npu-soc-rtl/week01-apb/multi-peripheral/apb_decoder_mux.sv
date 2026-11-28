`timescale 1ns/1ps

module apb_decoder_mux #(
    parameter integer NUM_PERIPHERALS = 4
) (
    input  logic                             psel,
    input  logic                             penable,
    input  logic [31:0]                      paddr,
    output logic [NUM_PERIPHERALS-1:0]       psel_targets,
    output logic [31:0]                      local_paddr,
    input  logic [NUM_PERIPHERALS-1:0][31:0] prdata_targets,
    input  logic [NUM_PERIPHERALS-1:0]       pready_targets,
    input  logic [NUM_PERIPHERALS-1:0]       pslverr_targets,
    output logic [31:0]                      prdata,
    output logic                             pready,
    output logic                             pslverr
);
    // Each target occupies one consecutive 4 KiB page starting at address zero.
    assign local_paddr = {20'b0, paddr[11:0]};

    for (genvar i = 0; i < NUM_PERIPHERALS; i++) begin : decode_target
        localparam logic [31:0] TARGET_PAGE = i;
        // Inspect the complete page number. Each PSELx includes Setup and Access.
        assign psel_targets[i] = psel && ({12'b0, paddr[31:12]} == TARGET_PAGE);
    end

    always_comb begin
        // A selected but unmapped Access completes immediately with an error.
        prdata  = 32'b0;
        pready  = psel && penable;
        pslverr = psel && penable;
        for (int i = 0; i < NUM_PERIPHERALS; i++) begin
            if (psel_targets[i]) begin
                prdata  = prdata_targets[i];
                pready  = pready_targets[i];
                pslverr = pslverr_targets[i];
            end
        end
    end
endmodule
