// IF stage: instruction fetch and program counter
//
// codemem is synchronous, so it is given the NEXT address. After each enabled
// clock edge INS = mem[PCV], and both belong to the instruction now in ID.
module fetch (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        ADVANCE,  // 1 = move on, 0 = hold PC and re-read the same address
    input  logic        TAKEN,    // jump taken in EX: fetch from TARGET instead of PCV + 1
    input  logic [15:0] TARGET,
    input  logic [15:0] MEMDATA,
    output logic [15:0] INS,
    output logic [15:0] PCV,
    output logic [15:0] MEMADDR
);
    logic [15:0] PCNEXT;

    assign PCNEXT = TAKEN ? TARGET : PCV + 16'd1;
    assign INS = MEMDATA;

    // Program Counter Logic

    always_comb begin
        if (!rst_n) MEMADDR = '0; // reset MEMADDR
        else if (ADVANCE) MEMADDR = PCNEXT;
        else MEMADDR = PCV;
    end

    always_ff @(posedge clk) begin //update on rising edge only
        if (!rst_n) PCV <= '0; // reset PC
        else if (ADVANCE) PCV <= PCNEXT; // gets the next addr
    end

endmodule

// notes*
// long combinational path (EX flags/operands -> TARGET -> codemem address)
// so may be slow at high clockspeeds
