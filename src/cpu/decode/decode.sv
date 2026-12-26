// ID stage: instruction decoding and operand selection
//
// Holds the register file (written by the instruction in WB) and the EXT register.
module decode (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        ADVANCE,  // 0 = pipeline frozen
    input  logic        FLUSH,    // the instruction in ID is being thrown away
    input  logic [15:0] INS,

    // register write port, driven from WB
    input  logic        WEN_W,
    input  logic [2:0]  AD_W,
    input  logic [15:0] DIN_W,

    // operands
    output logic [2:0]  A, B,     // source registers, used by the forwarding unit
    output logic [15:0] RA, RB,
    output logic [15:0] IMM,

    // register write
    output logic        WEN,
    output logic [2:0]  AD,

    // controls for EX
    output logic        OP2SEL, PCWRITE, MEMLDR, MEMSTR,
    output logic [2:0]  ALUOPC,
    output logic [3:0]  SCNT,
    output logic [1:0]  SHIFTOPC,
    output logic        CVEN, NZEN, JMP,
    output logic [3:0]  JMPCOND
);

    logic        AD1SEL, EXT;
    logic [2:0]  C;
    logic [15:0] IMMS8, IMMS5, IMMEXT;
    logic [15:0] DOUT2, DOUT3;

    dpdecode dpdecode_i (
        .INS(INS),
        .OP2SEL(OP2SEL), .AD1SEL(AD1SEL), .WEN1(WEN), .PCWRITE(PCWRITE), .EXT(EXT), .MEMLDR(MEMLDR), .MEMSTR(MEMSTR),
        .A(A), .B(B), .C(C), .ALUOPC(ALUOPC),
        .SCNT(SCNT),
        .SHIFTOPC(SHIFTOPC),
        .IMMS8(IMMS8), .IMMS5(IMMS5)
    );

    controldecode controldecode_i (
        .IMMEXT(IMMEXT), .INS(INS),
        .CVEN(CVEN), .NZEN(NZEN),
        .JMPCOND(JMPCOND), .JMP(JMP), .JOFFSET()
    );

    assign AD = AD1SEL ? A : C;

    register_file rf (
        .clk(clk),
        .WEN1(WEN_W & ADVANCE),
        .AD1(AD_W),
        .DIN1(DIN_W),
        .AD2(A),
        .AD3(B),
        .DOUT2(DOUT2),
        .DOUT3(DOUT3)
    );

    // WB -> ID bypass: a register written on this edge is read as its new value
    forward wb_to_id (
        .WEN(WEN_W), .AD(AD_W), .DIN(DIN_W),
        .A(A), .B(B),
        .RA_IN(DOUT2), .RB_IN(DOUT3),
        .RA_OUT(RA), .RB_OUT(RB)
    );

    // EXT register: EXT #n gives the top byte of the NEXT instruction's imm8
    logic       ext_valid;
    logic [7:0] ext_byte;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            ext_valid <= 1'b0;
            ext_byte  <= 8'd0;
        end else if (ADVANCE) begin
            ext_valid <= EXT & ~FLUSH; // an EXT on the wrong path must have no effect
            ext_byte  <= INS[7:0];
        end
    end

    assign IMMEXT = ext_valid ? {ext_byte, INS[7:0]} : IMMS8;

    // only LDR/STR Ra, [Rb, #imm5] uses imm5
    assign IMM = ((MEMLDR | MEMSTR) & ~INS[8]) ? IMMS5 : IMMEXT;

endmodule
