module codemem(
    input  logic        clk,
    input  logic [15:0] ADDR,
    input  logic [7:0]  WRITE_ADDR,
    input  logic [15:0] WRITE_DATA,
    input  logic        WRITE_EN,
    output logic [15:0] DOUT
);

`ifdef SYNTHESIS
`define CODEMEM_USE_SRAM
`elsif SIM_SRAM_MACRO
`define CODEMEM_USE_SRAM
`endif

`ifdef CODEMEM_USE_SRAM
`undef CODEMEM_USE_SRAM
// loader owns single port while writing instructions
RM_IHPSG13_1P_256x16_c2_bm_bist sram (
    .A_CLK(clk),
    .A_MEN(1'b1),
    .A_WEN(WRITE_EN),
    .A_REN(!WRITE_EN),
    .A_ADDR(WRITE_EN ? WRITE_ADDR : ADDR[7:0]),
    .A_DIN(WRITE_DATA),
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

// on rising edge set DOUT = word found by indexing the bottom 8 bits of ADDR
// 8 bits is enough for 256 memory locations (otherwise we get lots of null values)
always_ff @(posedge clk) begin
    if (WRITE_EN) mem[WRITE_ADDR] <= WRITE_DATA;
    DOUT <= mem[ADDR[7:0]];
end
`endif

endmodule
