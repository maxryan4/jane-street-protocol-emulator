// instruction fetch and program counter
module fetch (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [15:0] PCNEXT,
    input  logic        CPEN,
    input  logic [15:0] MEMDATA,
    input  logic        MEMLDR, // comes from dpdecode !!
    output logic        STALL,
    output logic [15:0] INS,
    output logic [15:0] PCV,
    output logic [15:0] RETADR,
    output logic [15:0] MEMADDR
);
    logic ld_wait; // flag if it is the second cycle of a load
    assign RETADR = PCV + 16'd1; // ADD1 block
    assign INS = MEMDATA;

    // Program Counter Logic

    always_comb begin
        if (!rst_n) MEMADDR = '0; // reset MEMADDR
        else if (CPEN && !STALL) MEMADDR = PCNEXT;
        else MEMADDR = PCV;
    end

    always_ff @(posedge clk) begin //update on rising edge only
        if (!rst_n) PCV <= '0; // reset PC
        else if (CPEN && !STALL) PCV <= PCNEXT; // gets the next addr
    end

    // stalling when current instruction is load
    assign STALL = MEMLDR & !ld_wait;

    // changes the wait flag based on STALL
    // it is 1 after a stall and 0 before
    always_ff @(posedge clk) begin
        if (!rst_n) ld_wait <= 0;
        else ld_wait <= STALL;
    end

endmodule

// notes*
// long combinational path so may be slow at high clockspeeds
// assumes CPEN stays high during both cycles of a load