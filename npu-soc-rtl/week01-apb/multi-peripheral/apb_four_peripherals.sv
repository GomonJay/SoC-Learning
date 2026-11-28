`timescale 1ns/1ps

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

    input  logic [3:0]        busy_i,
    output logic [3:0]        enable_o,
    output logic [3:0]        start_o,
    output logic [3:0][31:0]  config_o
);
    localparam int NUM_PERIPHERALS = 4;

    logic [NUM_PERIPHERALS-1:0] psel_targets, pready_targets, pslverr_targets;
    logic [NUM_PERIPHERALS-1:0][31:0] prdata_targets;
    logic [31:0] local_paddr;

    apb_decoder_mux #(.NUM_PERIPHERALS(NUM_PERIPHERALS)) fabric (
        .psel, .penable, .paddr, .psel_targets, .local_paddr,
        .prdata_targets, .pready_targets, .pslverr_targets,
        .prdata, .pready, .pslverr
    );

    // The clock and request payload are shared. Each instance has its own select and state.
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
