// programmable i/o peripheral

module pio #(
    parameter int WIDTH = 16
) (
    input logic clk,
    input logic rst_n,

    input logic host_valid,
    input logic host_write,
    input logic [4:0] host_addr,
    input logic [WIDTH-1:0] host_wdata,
    output logic [WIDTH-1:0] host_rdata,
    output logic [15:0] pio_imem_rdata,

    input logic [7:0] pin_in,
    output logic [7:0] pin_out,
    output logic [7:0] pin_oe
);

  logic run;
  logic start;
  logic stop;
  logic tick;
  logic [WIDTH-1:0] divider;

  logic instruction_fault;
  logic imem_write;
  logic [15:0] imem_rdata;
  logic [3:0] unused_pc;
  logic [3:0] fetch_addr;
  logic [15:0] instruction;

  logic write_out;
  logic write_oe;
  logic [2:0] write_pin;
  logic write_value;
  logic [7:0] sampled_pins;
  logic [2:0] sample_pin;
  logic sampled_bit;
  logic side_write;
  logic [2:0] side_pin;
  logic side_value;

  logic shift_in;
  logic shift_out;
  logic serial_out_bit;

  logic tx_push;
  logic tx_full;
  logic tx_empty;
  logic pull_tx;
  logic [WIDTH-1:0] tx_data;

  logic push_rx;
  logic rx_pop;
  logic rx_full;
  logic rx_empty;
  logic [WIDTH-1:0] rx_data;
  logic [WIDTH-1:0] rx_head;

  assign sampled_bit = sampled_pins[sample_pin];
  assign pio_imem_rdata = imem_rdata;

  reg_interface #(.WIDTH(WIDTH)) cpu_reg_interface (
    .clk(clk),
    .rst_n(rst_n),
    .host_valid(host_valid),
    .host_write(host_write),
    .host_addr(host_addr),
    .host_wdata(host_wdata),
    .host_rdata(host_rdata),
    .imem_rdata(imem_rdata),
    .imem_write(imem_write),
    .tx_full(tx_full),
    .tx_empty(tx_empty),
    .tx_push(tx_push),
    .rx_full(rx_full),
    .rx_empty(rx_empty),
    .rx_data(rx_head),
    .rx_pop(rx_pop),
    .instruction_fault(instruction_fault),
    .run(run),
    .start(start),
    .stop(stop),
    .divider(divider),
    .side_pin(side_pin)
  );

  imem instruction_memory (
    .clk(clk),
    .host_write(imem_write),
    .host_addr(host_addr[3:0]),
    .host_wdata(16'(host_wdata)),
    .host_rdata(imem_rdata),
    .pc(fetch_addr),
    .instruction(instruction)
  );

  clkdiv #(.WIDTH(WIDTH)) clock_divider (
    .clk(clk),
    .rst_n(rst_n),
    .run(run && !stop),
    .divider(divider),
    .tick(tick)
  );

  sequencer instruction_sequencer (
    .clk(clk),
    .rst_n(rst_n),
    .start(start),
    .tick(tick),
    .instruction(instruction),
    .pc(unused_pc),
    .fetch_addr(fetch_addr),
    .fault(instruction_fault),
    .sampled_bit(sampled_bit),
    .sample_pin(sample_pin),
    .serial_out_bit(serial_out_bit),
    .write_out(write_out),
    .write_oe(write_oe),
    .write_pin(write_pin),
    .write_value(write_value),
    .side_write(side_write),
    .side_value(side_value),
    .tx_empty(tx_empty),
    .rx_full(rx_full),
    .shift_in(shift_in),
    .shift_out(shift_out),
    .push_rx(push_rx),
    .pull_tx(pull_tx)
  );

  pins gpio (
    .clk(clk),
    .rst_n(rst_n),
    .pin_in(pin_in),
    .sampled_pins(sampled_pins),
    .pin_out(pin_out),
    .pin_oe(pin_oe),
    .write_out(write_out),
    .write_oe(write_oe),
    .write_pin(write_pin),
    .write_value(write_value),
    .side_write(side_write),
    .side_pin(side_pin),
    .side_value(side_value)
  );

  shift_reg #(.WIDTH(WIDTH)) shift_registers (
    .clk(clk),
    .rst_n(rst_n),
    .start(start),
    .shift_in(shift_in),
    .shift_out(shift_out),
    .push_rx(push_rx),
    .pull_tx(pull_tx),
    .pin_bit(sampled_bit),
    .serial_out_bit(serial_out_bit),
    .tx_data(tx_data),
    .rx_data(rx_data)
  );

  fifo #(.WIDTH(WIDTH)) tx_fifo (
    .clk(clk),
    .rst_n(rst_n),
    .push(tx_push),
    .push_data(host_wdata),
    .full(tx_full),
    .pop(pull_tx),
    .pop_data(tx_data),
    .empty(tx_empty)
  );

  fifo #(.WIDTH(WIDTH)) rx_fifo (
    .clk(clk),
    .rst_n(rst_n),
    .push(push_rx),
    .push_data(rx_data),
    .full(rx_full),
    .pop(rx_pop),
    .pop_data(rx_head),
    .empty(rx_empty)
  );

endmodule
