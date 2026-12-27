module top (
    input logic clk,
    input logic rst_n,
    input logic load,
    input logic serial_data,
    input logic serial_valid,
    input logic [7:0] pin_in,
    output logic [7:0] pin_out,
    output logic [7:0] pin_oe
);

  logic [15:0] imem_addr, imem_dout;
  logic [15:0] dmem_addr, dmem_din, dmem_dout;
  logic dmem_wen, dmem_ren;
  logic [15:0] ram_dout, pio_rdata, pio_imem_rdata, pio_rdata_w;
  logic pio_select, pio_read_w, pio_imem_read_w;
  logic [7:0] imem_write_addr;
  logic [15:0] imem_write_data;
  logic imem_write_en;

  // reserve 0x0100 to 0x011f for pio
  assign pio_select = dmem_addr[15:5] == 11'h008;

  cpu cpu_i (
    .clk(clk),
    .rst_n(rst_n && !load),
    .CPEN(!load),
    .IMEM_ADDR(imem_addr),
    .IMEM_DOUT(imem_dout),
    .DMEM_ADDR(dmem_addr),
    .DMEM_DIN(dmem_din),
    .DMEM_WEN(dmem_wen),
    .DMEM_REN(dmem_ren),
    .DMEM_DOUT(dmem_dout)
  );

  codemem codemem_i (
    .clk(clk),
    .ADDR(imem_addr),
    .WRITE_ADDR(imem_write_addr),
    .WRITE_DATA(imem_write_data),
    .WRITE_EN(imem_write_en),
    .DOUT(imem_dout)
  );

  instr_loader instr_loader_i (
    .clk(clk),
    .rst_n(rst_n),
    .load(load),
    .serial_data(serial_data),
    .serial_valid(serial_valid),
    .write_addr(imem_write_addr),
    .write_data(imem_write_data),
    .write_en(imem_write_en)
  );

  datamem datamem_i (
    .clk(clk),
    .ADDR(dmem_addr),
    .DIN(dmem_din),
    .WEN(dmem_wen && !pio_select),
    .REN(dmem_ren && !pio_select),
    .DOUT(ram_dout)
  );

  pio pio_i (
    .clk(clk),
    .rst_n(rst_n),
    .host_valid(pio_select && (dmem_wen || dmem_ren)),
    .host_write(dmem_wen),
    .host_addr(dmem_addr[4:0]),
    .host_wdata(dmem_din),
    .host_rdata(pio_rdata),
    .pio_imem_rdata(pio_imem_rdata),
    .pin_in(pin_in),
    .pin_out(pin_out),
    .pin_oe(pin_oe)
  );

  // capture combinational pio reads and retain selection for writeback
  always_ff @(posedge clk) begin
    if (dmem_ren) begin
      pio_read_w <= pio_select;
      pio_imem_read_w <= dmem_addr[4];
      pio_rdata_w <= pio_rdata;
    end
  end

  // pio instruction memory and data ram already provide registered reads
  assign dmem_dout = pio_read_w ? (pio_imem_read_w ? pio_imem_rdata : pio_rdata_w) : ram_dout;

endmodule
