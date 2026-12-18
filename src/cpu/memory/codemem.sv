module codemem(
    input  logic        clk,
    input  logic [15:0] ADDR,
    output logic [15:0] DOUT
);

// 256 words, each 16 bits
logic [15:0] mem [0:255];
// each 16 bit instruction is loaded from the hex file *temporary until we finalise the instruction set*
initial begin
    $readmemh("firmware.hex", mem);
end

// on rising edge set DOUT = word found by indexing the bottom 8 bits of ADDR
// 8 bits is enough for 256 memory locations (otherwise we get lots of null values)
always_ff @(posedge clk) begin
    DOUT <= mem[ADDR[7:0]];
end

endmodule