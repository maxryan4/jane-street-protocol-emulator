// instruction decoding and operand selection
module decode (
    input logic     clk,
    input logic     [15:0] INS,
    input logic     [15:0] DIN1,
    output logic    [15:0] DOUT2, DOUT3,
    output logic    [15:0] ALUOUT, MEMOUT
    output logic    OP2SEL, WEN1, PCWRITE, EXT, MEMLDR, MEMSTR,
    output logic    [2:0] ALUOPC,
    output logic    [3:0] SCNT,
    output logic    [1:0] SHIFTOPC,
    output logic    [15:0] IMMS8, IMMS5
);

    logic       OP2SEL, AD1SEL, WEN1, PCWRITE, EXT, MEMLDR, MEMSTR;
    logic       [2:0] A, B, C, ALUOPC;
    logic       [3:0] SCNT;
    logic       [1:0] SHIFTOPC;
    logic       [15:0] IMMS8, IMMS5;
    logic       [15:0] DIN1, DOUT2, DOUT3;
    logic       [15:0] ALUOUT, MEMOUT;

    dpdecode dpdecode_i(
        .INS(INS),
        .OP2SEL(OP2SEL), .AD1SEL(AD1SEL), .WEN1(WEN1), .PCWRITE(PCWRITE), .EXT(EXT), .MEMLDR(MEMLDR), .MEMSTR(MEMSTR),
        .A(A), .B(B), .C(C), .ALUOPC(ALUOPC),
        .SCNT(SCNT),
        .SHIFTOPC(SHIFTOPC),
        .IMMS8(IMMS8), .IMMS5(IMMS5)
    );

    register_file rf (
        .clk(clk),
        .WEN1(WEN1),
        .AD1(AD1SEL ? A : C),
        .DIN1(DIN1),
        .AD2(A),
        .AD3(B),
        .DOUT2(DOUT2),
        .DOUT3(DOUT3)
    );

endmodule