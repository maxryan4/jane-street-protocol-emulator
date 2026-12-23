// arithmetic and logic operations
module alu(
    input logic [2:0] aluopc,
    input logic [3:0] scnt,
    input logic [1:0] shiftopc,
    input logic flagcin,
    input logic [15:0] rb,
    input logic [15:0] imm,
    input logic op2sel,
    input logic [15:0] ra,
    output logic flagc,
    output logic flagv,
    output logic [15:0] out
);
    logic [15:0] shiftout;
    logic sftout;
    shift shiftrg(.in(rb),.scnt(scnt),.shiftopc(shiftopc),.sftin(flagcin),.out(shiftout),.sftout(sftout));

    logic addsubcin;
    logic invert;
    aludecode aludc(.flagcin(flagcin),.aluopc(aluopc),.invert(invert),.addsubcin(addsubcin));

    logic cout;
    logic asv;
    logic [15:0] asout;
    logic [15:0] op2;
    assign op2 = op2sel ? imm : rb;

    addsub as(.inb(op2),.ina(ra),.invert(invert),.addsubcin(addsubcin),.out(asout),.carryout(cout),.flagv(asv));

    always_comb begin
        case (aluopc)
            3'd0:    out = op2;       // MOV
            3'd5:    out = ra & op2;  // AND
            3'd7:    out = shiftout;  // LSL, LSR, ASR, XSR
            default: out = asout;     // ADD, SUB, ADC, SBC, CMP
        endcase
    end

    // shifts: C is the last bit shifted out, V is cleared
    logic is_shift;
    assign is_shift = (aluopc == 3'd7);
    assign flagc = is_shift ? sftout : cout;
    assign flagv = ~is_shift & asv;

endmodule

// one right shifter: a left shift flips the bits, shifts right, and flips back
module shift (
    input  logic [15:0] in,
    input  logic [3:0]  scnt,
    input  logic [1:0]  shiftopc,  // 0 LSL, 1 LSR, 2 ASR, 3 XSR
    input  logic        sftin,
    output logic [15:0] out,
    output logic        sftout
);
    logic        is_left, fill_bit;
    logic [15:0] data_in, stage1, stage2, stage4, stage8;

    function automatic logic [15:0] flip_bits(input logic [15:0] val);
        for (int k = 0; k < 16; k++) flip_bits[k] = val[15 - k];
    endfunction

    assign is_left = (shiftopc == 2'd0);

    // bit shifted in: 0 for LSL/LSR, the sign bit for ASR, the C flag for XSR
    assign fill_bit = shiftopc[1] & (shiftopc[0] ? sftin : in[15]);

    assign data_in = is_left ? flip_bits(in) : in;

    assign stage1 = scnt[0] ? {fill_bit,      data_in[15:1]} : data_in;
    assign stage2 = scnt[1] ? {{2{fill_bit}}, stage1[15:2]}  : stage1;
    assign stage4 = scnt[2] ? {{4{fill_bit}}, stage2[15:4]}  : stage2;
    assign stage8 = scnt[3] ? {{8{fill_bit}}, stage4[15:8]}  : stage4;

    assign out = is_left ? flip_bits(stage8) : stage8;

    assign sftout = (scnt == 4'd0) ? sftin : data_in[scnt - 4'd1];
endmodule

module aludecode(
    input logic flagcin,
    input logic [2:0] aluopc,
    output logic invert,
    output logic addsubcin
);
    always_comb begin
        case (aluopc)
            3'd2, 3'd6: begin invert = 1'b1; addsubcin = 1'b1;    end // SUB, CMP
            3'd3:       begin invert = 1'b0; addsubcin = flagcin; end // ADC
            3'd4:       begin invert = 1'b1; addsubcin = flagcin; end // SBC
            default:    begin invert = 1'b0; addsubcin = 1'b0;    end // ADD
        endcase
    end
endmodule

module addsub(
    input logic [15:0] inb,
    input logic [15:0] ina,
    input logic invert,
    input logic addsubcin,
    output logic [15:0] out,
    output logic carryout,
    output logic flagv
);
    logic [15:0] true_b;
    logic [16:0] sum;
    assign true_b = invert ? ~inb : inb;
    assign sum = ina + true_b + addsubcin;
    assign out = sum[15:0];
    assign carryout = sum[16];
    assign flagv = (ina[15] == true_b[15]) && (out[15] != ina[15]);

endmodule
