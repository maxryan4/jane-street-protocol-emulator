module codemem(
    input  logic        clk,
    input  logic [15:0] ADDR,
    input  logic [7:0]  WRITE_ADDR,
    input  logic [15:0] WRITE_DATA,
    input  logic        WRITE_EN,
    output logic [15:0] DOUT
);

// 256 words, each 16 bits
logic [15:0] mem [0:255];

// on rising edge set DOUT = word found by indexing the bottom 8 bits of ADDR
// 8 bits is enough for 256 memory locations (otherwise we get lots of null values)
always_ff @(posedge clk) begin
    if (WRITE_EN) mem[WRITE_ADDR] <= WRITE_DATA;
    DOUT <= mem[ADDR[7:0]];
end

endmodule
