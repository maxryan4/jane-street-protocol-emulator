`default_nettype none
`timescale 1ns / 1ps

// cpu connected to the real codemem and datamem
// tests load programs and inspect state directly through the hierarchy
module tb_cpu (
    input logic clk,
    input logic rst_n,
    input logic CPEN
);

  logic [15:0] imem_addr, imem_dout;
  logic [15:0] dmem_addr, dmem_din, dmem_dout;
  logic        dmem_wen, dmem_ren;

  cpu u_cpu (
      .clk(clk), .rst_n(rst_n), .CPEN(CPEN),
      .IMEM_ADDR(imem_addr), .IMEM_DOUT(imem_dout),
      .DMEM_ADDR(dmem_addr), .DMEM_DIN(dmem_din),
      .DMEM_WEN(dmem_wen), .DMEM_REN(dmem_ren), .DMEM_DOUT(dmem_dout)
  );

  codemem u_codemem (
      .clk(clk),
      .ADDR(imem_addr),
      .WRITE_ADDR(8'b0),
      .WRITE_DATA(16'b0),
      .WRITE_EN(1'b0),
      .DOUT(imem_dout)
  );

  datamem u_datamem (
      .clk(clk), .ADDR(dmem_addr), .DIN(dmem_din),
      .WEN(dmem_wen), .REN(dmem_ren), .DOUT(dmem_dout)
  );

endmodule

`default_nettype wire
