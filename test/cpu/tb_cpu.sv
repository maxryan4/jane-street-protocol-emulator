`default_nettype none
`timescale 1ns / 1ps

// testbench can take over memory ports for setup and readback
module tb_cpu (
    input logic clk,
    input logic rst_n,
    input logic CPEN,
    input logic mem_access,
    input logic mem_write,
    input logic [7:0] mem_addr,
    input logic [15:0] imem_write_data,
    input logic [15:0] dmem_write_data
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
      .WRITE_ADDR(mem_addr),
      .WRITE_DATA(imem_write_data),
      .WRITE_EN(mem_access && mem_write),
      .DOUT(imem_dout)
  );

  datamem u_datamem (
      .clk(clk),
      .ADDR(mem_access ? {8'b0, mem_addr} : dmem_addr),
      .DIN(mem_access ? dmem_write_data : dmem_din),
      .WEN(mem_access ? mem_write : dmem_wen),
      .REN(mem_access ? !mem_write : dmem_ren),
      .DOUT(dmem_dout)
  );

endmodule

`default_nettype wire
