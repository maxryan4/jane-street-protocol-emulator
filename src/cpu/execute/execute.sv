// instruction execution and result selection
// implementation of full controlpath using NEXT, CONTROLDECODE

module execute (
    input  logic        clk,
    input  logic [15:0] RA,
    input  logic        ND,
    input  logic        ZD,
    input  logic        CD,
    input  logic        VD,
    input  logic        CPEN,
    input  logic [15:0] IMMEXT,
    input  logic [15:0] C1,
    
    input  logic [15:0] PCNEXT,
    input  logic [15:0] MEMDATA,
    
    output logic [15:0] PCV,
    output logic [15:0] RETADR,
    output logic [15:0] MEMADDR,
    output logic        FLAGC,
    output logic [15:0] INS
);
  
    logic CV_EN;
    logic NZ_EN;
    logic [3:0] jmp_cond;
    logic jmp;
    logic [15:0] j_offset;
    logic G1;
    logic G2;
    logic FFN;
    logic FFZ;
    logic FFC;
    logic FFV;

    logic [15:0] pcnext;
    logic [15:0] PC_Q; // acts as input PC to NEXT

    // 4 registers 
    always_ff @(posedge clk) begin
        if (G2) FFN <= ND;
    end
    always_ff @(posedge clk) begin
        if (G2) FFZ <= ZD;
    end
    always_ff @(posedge clk) begin       
        if (G1) FFC <= CD;
    end
    always_ff @(posedge clk) begin
        if (G1) FFV <= VD;
    end

    assign G1 = CPEN & CV_EN;
    assign G2 = CPEN & NZ_EN;
    

    // I/O of CONTROLDECODE block
    controldecode c_decode ( .IMMEXT(IMMEXT), .INS(INS),
                             .CVEN(CV_EN), .NZEN(NZ_EN),
                             .JMPCOND(jmp_cond), .JMP(jmp), .JOFFSET(j_offset) );
    // I/O of NEXT block
    next pc_next ( .FLAGN(FFN), .FLAGZ(FFZ), .FLAGC(FFC), .FLAGV(FFV), .RA(RA),
                   .JMPCOND(jmp_cond), .JMP(jmp), .OFFSET(j_offset),
                   .PC(PC_Q), .PCNEXT(pcnext));
    
 

    // PROGRAM COUNTER REGISTER
    always_ff @(posedge clk) begin
        if (CPEN) PC_Q <= pcnext;
    end

    // output assignments
    assign PCV = PC_Q;
    assign MEMADDR = PC_Q;
    assign INS     = MEMDATA;
    assign FLAGC = FFC;
    assign RETADR = C1 + PC_Q;
endmodule