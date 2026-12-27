/*
 * Copyright (c) 2026 ICARUS
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_ic_icarus_protocol_emulator (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  top top_i (
    .clk(clk),
    .rst_n(rst_n),
    .load(ui_in[0]),
    .serial_data(ui_in[1]),
    .serial_valid(ui_in[2]),
    .pin_in(uio_in),
    .pin_out(uio_out),
    .pin_oe(uio_oe)
  );

  assign uo_out = 0;
  wire _unused = &{ena, ui_in[7:3], 1'b0};

endmodule
