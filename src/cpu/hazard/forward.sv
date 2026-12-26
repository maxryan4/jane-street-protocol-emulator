// forwarding unit: replaces an old register value with the one WB is about to write
//
// Used twice:
//   WB -> EX (in cpu)    : the previous instruction wrote a register this one needs
//   WB -> ID (in decode) : the instruction two before did
// R0 is an ordinary register in EEP1, so it is forwarded like any other.
module forward (
    // the write happening in WB
    input  logic        WEN,
    input  logic [2:0]  AD,
    input  logic [15:0] DIN,

    // the registers being read, and the values read for them
    input  logic [2:0]  A, B,
    input  logic [15:0] RA_IN, RB_IN,

    output logic [15:0] RA_OUT, RB_OUT
);

    assign RA_OUT = (WEN && (AD == A)) ? DIN : RA_IN;
    assign RB_OUT = (WEN && (AD == B)) ? DIN : RB_IN;

endmodule
