// controldecode

module controldecode(
    input  logic [15:0] IMMEXT,
    input  logic [15:0] INS,
    output logic CVEN,
    output logic NZEN,
    output logic [3:0] JMPCOND,
    output logic JMP,
    output logic [15:0] JOFFSET
);

endmodule