// COND: decides whether a conditional jump is taken, and flags a return.

module cond (
  input  logic       FLAGN,     // Negative
  input  logic       FLAGZ,     // Zero
  input  logic       FLAGC,     // Carry
  input  logic       FLAGV,     // oVerflow
  input  logic [3:0] JMPCOND,   // MSB being bit 3
  output logic       JUMP,      // Jump
  output logic       RET        // Return
);

  logic mux_out;   
  logic [2:0] sel;
  assign sel = JMPCOND[3:1];

  always_comb begin
    case (sel)
      3'b001:  mux_out = FLAGZ;   // select 1: Z
      3'b010:  mux_out = FLAGC;   // select 2: C
      3'b011:  mux_out = FLAGN;   // select 3: N
      3'b100:  mux_out = (FLAGN == FLAGV);            // select 4: JGE / JLT (signed)
      3'b101:  mux_out = (FLAGN == FLAGV) & ~FLAGZ;   // select 5: JGT / JLE (signed)
      3'b110:  mux_out = FLAGC & ~FLAGZ;              // select 6: JHI / JLS (unsigned)
      default: mux_out = 1'b1;    // 0: JMP, 7: JSR / RET
    endcase
  end

  assign JUMP = JMPCOND[0] ^ mux_out;

  assign RET  = JMPCOND[3:0] == 4'b1111;

endmodule