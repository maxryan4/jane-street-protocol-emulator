// hazard unit: decides when the pipeline moves and what gets thrown away
//
// Data hazards never need a stall: forward.sv covers them all, including a load
// followed by a use, because datamem's output is ready at the start of WB.
module hazard (
    input  logic CPEN,     // 0 = freeze the whole CPU
    input  logic TAKEN,    // the instruction in EX is a taken jump
    output logic ADVANCE,  // every pipeline register loads on this clock edge
    output logic FLUSH     // the instruction in ID is on the wrong path: turn it into a bubble
);

    assign ADVANCE = CPEN;
    assign FLUSH   = CPEN & TAKEN;

endmodule
