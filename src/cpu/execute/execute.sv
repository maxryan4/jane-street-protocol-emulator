// EX stage: instruction execution and result selection
//
// Runs the ALU, holds the N,Z,C,V flags, works out the data memory address and
// decides jumps using NEXT. The PC register itself is in fetch.
module execute (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        ADVANCE,   // 0 = pipeline frozen

    // operands (already forwarded)
    input  logic [15:0] PC,        // address of this instruction
    input  logic [15:0] RA,
    input  logic [15:0] RB,
    input  logic [15:0] IMM,

    // controls
    input  logic        OP2SEL, PCWRITE,
    input  logic [2:0]  ALUOPC,
    input  logic [3:0]  SCNT,
    input  logic [1:0]  SHIFTOPC,
    input  logic        CVEN, NZEN, JMP,
    input  logic [3:0]  JMPCOND,

    output logic [15:0] RESULT,    // value to write back (loads are picked in WB)
    output logic [15:0] MEMADDR,   // data memory address
    output logic        TAKEN,     // 1 = jump to TARGET
    output logic [15:0] TARGET
);

    logic FFN, FFZ, FFC, FFV;
    logic CD, VD;
    logic [15:0] ALUOUT;

    alu alu_i (
        .aluopc(ALUOPC), .scnt(SCNT), .shiftopc(SHIFTOPC),
        .flagcin(FFC),
        .ra(RA), .rb(RB), .imm(IMM), .op2sel(OP2SEL),
        .flagc(CD), .flagv(VD), .out(ALUOUT)
    );

    // flag registers
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            {FFN, FFZ, FFC, FFV} <= 4'b0000;
        end else if (ADVANCE) begin
            if (NZEN) begin
                FFN <= ALUOUT[15];
                FFZ <= (ALUOUT == 16'd0);
            end
            if (CVEN) begin
                FFC <= CD;
                FFV <= VD;
            end
        end
    end

    // I/O of NEXT block
    next pc_next (
        .FLAGN(FFN), .FLAGZ(FFZ), .FLAGC(FFC), .FLAGV(FFV), .RA(RA),
        .JMPCOND(JMPCOND), .JMP(JMP), .OFFSET(IMM),
        .PC(PC), .TAKEN(TAKEN), .PCNEXT(TARGET), .NZCV()
    );

    // [#imm8] or [Rb, #imm5]
    assign MEMADDR = OP2SEL ? IMM : RB + IMM;

    // JSR writes its return address, PC + 1, to R7
    assign RESULT = PCWRITE ? PC + 16'd1 : ALUOUT;

endmodule
