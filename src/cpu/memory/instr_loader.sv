module instr_loader (
    input logic clk,
    input logic rst_n,
    input logic load,
    input logic serial_data,
    input logic serial_valid,
    output logic [7:0] write_addr,
    output logic [15:0] write_data,
    output logic write_en
);

  logic [15:0] shift;
  logic [3:0] bit_count;
  logic [8:0] word_count;

  assign write_addr = word_count[7:0];
  assign write_data = {shift[14:0], serial_data};
  assign write_en = rst_n && load && serial_valid && bit_count == 4'd15 && !word_count[8];

  always_ff @(posedge clk) begin
    if (!rst_n || !load) begin
      shift <= 0;
      bit_count <= 0;
      word_count <= 0;
    end

    else if (serial_valid && !word_count[8]) begin
      shift <= write_data;
      bit_count <= bit_count + 1;
      if (bit_count == 4'd15) begin
        word_count <= word_count + 1;
      end
    end
  end

endmodule
