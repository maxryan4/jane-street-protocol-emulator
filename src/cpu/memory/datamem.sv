module datamem (
    input  logic        clk,
    input  logic [15:0] ADDR,
    input  logic [15:0] DIN,
    input  logic        WEN,
    input  logic        REN,  // read enable: DOUT holds its last value when low
    output logic [15:0] DOUT
);

`ifdef SYNTHESIS
`define DATAMEM_USE_SRAM
`elsif SIM_SRAM_MACRO
`define DATAMEM_USE_SRAM
`endif

`ifdef DATAMEM_USE_SRAM
`undef DATAMEM_USE_SRAM
RM_IHPSG13_1P_256x16_c2_bm_bist sram (
    .A_CLK(clk),
    .A_MEN(1'b1),
    .A_WEN(WEN),
    .A_REN(REN),
    .A_ADDR(ADDR[7:0]),
    .A_DIN(DIN),
    .A_DLY(1'b1),
    .A_DOUT(DOUT),
    .A_BM(16'hffff),
    .A_BIST_CLK(1'b0),
    .A_BIST_EN(1'b0),
    .A_BIST_MEN(1'b0),
    .A_BIST_WEN(1'b0),
    .A_BIST_REN(1'b0),
    .A_BIST_ADDR(8'd0),
    .A_BIST_DIN(16'd0),
    .A_BIST_BM(16'd0)
);
`else
// 256 words, each 16 bits
logic [15:0] mem [0:255];

// update only on rising edge
always_ff @(posedge clk) begin
    if (WEN) mem[ADDR[7:0]] <= DIN; // if write enabled, then store data
    if (REN) DOUT <= mem[ADDR[7:0]];
end
`endif

endmodule
