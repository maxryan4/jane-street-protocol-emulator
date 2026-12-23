// controldecode
// decides where the PC goes next, and which ALU flag registers update


module controldecode(
    input  logic [15:0] IMMEXT,
    input  logic [15:0] INS,
    output logic CVEN,
    output logic NZEN,
    output logic [3:0] JMPCOND,
    output logic JMP,
    output logic [15:0] JOFFSET
);
    // ALU 3-bit opcode
    logic [2:0] ALUOPC;
    assign ALUOPC = INS[14:12];

    // JMPCOND, JMP, OFFSET logic

    assign JMP = (INS[15:12] == 4'b1100);
    assign JMPCOND = INS[11:8];
    assign JOFFSET = IMMEXT;
    // CV enable, NZ enable outputs

    assign NZEN = ~INS[15];  // flags NZ always written by ALU instructions

    // INS[15]=0 is ALU instructions in EEP1 machine code
    // CVEN high for arithmetic ops and shifts, low for MOV (0) and AND (5)
    assign CVEN = ~INS[15] & (ALUOPC != 3'd0) & (ALUOPC != 3'd5);


endmodule