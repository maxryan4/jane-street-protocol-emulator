// cpu stage integration and control
//
// 4-stage EEP1 pipeline:
//
//   IF  | send the next PC to codemem
//   ID  | decode, read registers, build the immediate
//   EX  | forward, ALU, flags, jumps, send the address to datamem
//   WB  | write the register file
//
// The memories have registered outputs, so they are part of the pipeline registers:
// codemem's output is the IF/ID instruction, datamem's output is the EX/WB load data.
//
// Signal suffixes: _E = in EX, _W = in WB, none = IF/ID.
module cpu (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        CPEN,         // 1 = run, 0 = freeze

    // instruction memory: DOUT = mem[ADDR] one clock later
    output logic [15:0] IMEM_ADDR,
    input  logic [15:0] IMEM_DOUT,

    // data memory: DOUT = mem[ADDR] one clock after REN, then held until the next REN
    output logic [15:0] DMEM_ADDR,
    output logic [15:0] DMEM_DIN,
    output logic        DMEM_WEN,
    output logic        DMEM_REN,
    input  logic [15:0] DMEM_DOUT
);

    // ------------------------------------------------------------ hazard control
    logic        ADVANCE, FLUSH;
    logic        TAKEN;
    logic [15:0] TARGET;

    hazard hazard_i (
        .CPEN(CPEN), .TAKEN(TAKEN),
        .ADVANCE(ADVANCE), .FLUSH(FLUSH)
    );

    // ------------------------------------------------------------ IF
    logic [15:0] INS, PCV;

    fetch fetch_i (
        .clk(clk), .rst_n(rst_n),
        .ADVANCE(ADVANCE),
        .TAKEN(TAKEN), .TARGET(TARGET),
        .MEMDATA(IMEM_DOUT),
        .INS(INS), .PCV(PCV),
        .MEMADDR(IMEM_ADDR)
    );

    // ------------------------------------------------------------ ID
    logic [2:0]  A, B, AD, ALUOPC;
    logic [15:0] RA, RB, IMM;
    logic        WEN, OP2SEL, PCWRITE, MEMLDR, MEMSTR, CVEN, NZEN, JMP;
    logic [3:0]  SCNT, JMPCOND;
    logic [1:0]  SHIFTOPC;

    logic        WEN_W;
    logic [2:0]  AD_W;
    logic [15:0] DIN_W;

    decode decode_i (
        .clk(clk), .rst_n(rst_n),
        .ADVANCE(ADVANCE), .FLUSH(FLUSH),
        .INS(INS),
        .WEN_W(WEN_W), .AD_W(AD_W), .DIN_W(DIN_W),
        .A(A), .B(B), .RA(RA), .RB(RB), .IMM(IMM),
        .WEN(WEN), .AD(AD),
        .OP2SEL(OP2SEL), .PCWRITE(PCWRITE), .MEMLDR(MEMLDR), .MEMSTR(MEMSTR),
        .ALUOPC(ALUOPC), .SCNT(SCNT), .SHIFTOPC(SHIFTOPC),
        .CVEN(CVEN), .NZEN(NZEN), .JMP(JMP), .JMPCOND(JMPCOND)
    );

    // ------------------------------------------------------------ ID/EX register
    logic [2:0]  A_E, B_E, AD_E, ALUOPC_E;
    logic [15:0] PC_E, RA_E, RB_E, IMM_E;
    logic        WEN_E, OP2SEL_E, PCWRITE_E, MEMLDR_E, MEMSTR_E, CVEN_E, NZEN_E, JMP_E;
    logic [3:0]  SCNT_E, JMPCOND_E;
    logic [1:0]  SHIFTOPC_E;

    // everything that can change state: all 0 is a bubble
    always_ff @(posedge clk) begin
        if (!rst_n || FLUSH) begin
            {WEN_E, MEMLDR_E, MEMSTR_E, CVEN_E, NZEN_E, JMP_E} <= '0;
        end else if (ADVANCE) begin
            {WEN_E, MEMLDR_E, MEMSTR_E, CVEN_E, NZEN_E, JMP_E} <= {WEN, MEMLDR, MEMSTR, CVEN, NZEN, JMP};
        end
    end

    // everything else: ignored in a bubble, so needs no reset
    always_ff @(posedge clk) begin
        if (ADVANCE) begin
            PC_E       <= PCV;
            A_E        <= A;
            B_E        <= B;
            RA_E       <= RA;
            RB_E       <= RB;
            IMM_E      <= IMM;
            AD_E       <= AD;
            OP2SEL_E   <= OP2SEL;
            PCWRITE_E  <= PCWRITE;
            ALUOPC_E   <= ALUOPC;
            SCNT_E     <= SCNT;
            SHIFTOPC_E <= SHIFTOPC;
            JMPCOND_E  <= JMPCOND;
        end
    end

    // ------------------------------------------------------------ EX
    logic [15:0] RA_FWD, RB_FWD, RESULT;

    forward wb_to_ex (
        .WEN(WEN_W), .AD(AD_W), .DIN(DIN_W),
        .A(A_E), .B(B_E),
        .RA_IN(RA_E), .RB_IN(RB_E),
        .RA_OUT(RA_FWD), .RB_OUT(RB_FWD)
    );

    execute execute_i (
        .clk(clk), .rst_n(rst_n),
        .ADVANCE(ADVANCE),
        .PC(PC_E), .RA(RA_FWD), .RB(RB_FWD), .IMM(IMM_E),
        .OP2SEL(OP2SEL_E), .PCWRITE(PCWRITE_E),
        .ALUOPC(ALUOPC_E), .SCNT(SCNT_E), .SHIFTOPC(SHIFTOPC_E),
        .CVEN(CVEN_E), .NZEN(NZEN_E), .JMP(JMP_E), .JMPCOND(JMPCOND_E),
        .RESULT(RESULT), .MEMADDR(DMEM_ADDR),
        .TAKEN(TAKEN), .TARGET(TARGET)
    );

    assign DMEM_DIN = RA_FWD; // STR stores Ra
    assign DMEM_WEN = MEMSTR_E & ADVANCE;
    assign DMEM_REN = MEMLDR_E & ADVANCE;

    // ------------------------------------------------------------ EX/WB register
    logic        MEMLDR_W;
    logic [15:0] RESULT_W;

    always_ff @(posedge clk) begin
        if (!rst_n) WEN_W <= 1'b0;
        else if (ADVANCE) WEN_W <= WEN_E;
    end

    always_ff @(posedge clk) begin
        if (ADVANCE) begin
            AD_W     <= AD_E;
            MEMLDR_W <= MEMLDR_E;
            RESULT_W <= RESULT;
        end
    end

    // ------------------------------------------------------------ WB
    assign DIN_W = MEMLDR_W ? DMEM_DOUT : RESULT_W;

endmodule
