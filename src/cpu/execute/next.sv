// NEXT: computes the next value of the program counter.

module next (
  input  logic [15:0] PC,        // current program counter
  input  logic [15:0] OFFSET,    // sign-extended jump offset (JOFFSET)
  input  logic [15:0] RA,        // register value used by RET (R7)
  input  logic        JMP,       // 1 when the current instruction is a jump
  input  logic [3:0]  JMPCOND,   // jump condition field
  input  logic        FLAGN,
  input  logic        FLAGZ,
  input  logic        FLAGC,
  input  logic        FLAGV,
  output logic        TAKEN,      // 1 when PCNEXT is not simply PC + 1 (jump or return)
  output logic [15:0] PCNEXT,     // value the PC register will load
  output logic [3:0]  NZCV        // merge N,Z,C,V flags into a 4 bit signal
);

  // Internal wires
  logic jump_taken;   
  logic do_ret;       
  logic [15:0] sum;
  logic [15:0] mux1_out;   // offset or 1 selected
  logic g1; // select input for mux1
  logic g2; // select input for mux2

  cond u_cond ( .FLAGN(FLAGN), .FLAGZ(FLAGZ), .FLAGC(FLAGC), .FLAGV(FLAGV), .JMPCOND(JMPCOND), 
                .JUMP(jump_taken), .RET(do_ret));


  assign g1 = JMP & jump_taken; // g1 is HIGH if JMP (instruction is a jump) and if its condition is true
  assign g2 = JMP & do_ret; // g2 is HIGH (select RA) if JMP and JMPCOND bits = 1111 (special code to return from subroutine)

  assign TAKEN = g1 | g2;

  assign mux1_out = g1 ? OFFSET : 16'd1;

  assign sum = PC + mux1_out;    // PC + either OFFSET or 1

  assign PCNEXT = g2 ? RA : sum;  // next PC either return address, or output of adder

  assign NZCV = {FLAGN, FLAGZ, FLAGC, FLAGV}; //concatenate N,Z,C,V flags 
endmodule