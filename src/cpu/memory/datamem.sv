module datamem (
    input  logic        clk,
    input  logic [15:0] ADDR,
    input  logic [15:0] DIN,
    input  logic        WEN,
    input  logic        REN,  // read enable: DOUT holds its last value when low
    output logic [15:0] DOUT
);

// 256 words, each 16 bits
logic [15:0] mem [0:255];

// update only on rising edge
always_ff @(posedge clk) begin
    if (WEN) mem[ADDR[7:0]] <= DIN; // if write enabled, then store data
    if (REN) DOUT <= mem[ADDR[7:0]];
end

endmodule