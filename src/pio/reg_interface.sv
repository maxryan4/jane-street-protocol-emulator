module reg_interface #(
    parameter int WIDTH = 16
) (
    input logic clk,
    input logic rst_n,

    input logic host_valid,
    input logic host_write,
    input logic [4:0] host_addr,
    input logic [WIDTH-1:0] host_wdata,
    output logic [WIDTH-1:0] host_rdata,

    input logic [15:0] imem_rdata,
    output logic imem_write,

    input logic tx_full,
    input logic tx_empty,
    output logic tx_push,
    input logic rx_full,
    input logic rx_empty,
    input logic [WIDTH-1:0] rx_data,
    output logic rx_pop,

    input logic instruction_fault,
    output logic run,
    output logic start,
    output logic stop,
    output logic [WIDTH-1:0] divider,
    output logic [2:0] side_pin
);

  logic fault;
  logic write_request;
  logic read_request;
  logic write_ctrl;

  assign write_request = host_valid && host_write;
  assign read_request = host_valid && !host_write;
  assign write_ctrl = write_request && (host_addr == 5'h00);
  assign start = write_ctrl && !run && host_wdata[0];
  assign stop = write_ctrl && !host_wdata[0];
  assign imem_write = rst_n && write_request && !run && host_addr[4];
  assign tx_push = write_request && (host_addr == 5'h03);
  assign rx_pop = read_request && (host_addr == 5'h04);

  always_comb begin
    host_rdata = '0;

    if (read_request) begin
      case (host_addr)
        5'h00: host_rdata = WIDTH'(run);
        5'h01: host_rdata = WIDTH'({fault, rx_empty, rx_full, tx_empty, tx_full});
        5'h02: host_rdata = divider;
        5'h04: host_rdata = rx_data;
        5'h05: host_rdata = WIDTH'(side_pin);
        default: if (host_addr >= 5'h10) begin
          host_rdata = WIDTH'(imem_rdata);
        end
      endcase
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      run <= 1'b0;
      fault <= 1'b0;
      divider <= '0;
      side_pin <= 3'd0;
    end

    else begin
      if (start) begin
        run <= 1'b1;
        fault <= 1'b0;
      end

      else if (stop) begin
        run <= 1'b0;
      end

      else if (instruction_fault) begin
        run <= 1'b0;
        fault <= 1'b1;
      end

      if (write_request && !run && host_addr == 5'h02) begin
        divider <= host_wdata;
      end

      if (write_request && !run && host_addr == 5'h05) begin
        side_pin <= host_wdata[2:0];
      end
    end
  end

endmodule
