// state machine
module sequencer (
    input logic clk,
    input logic rst_n,
    input logic start,
    input logic tick,

    input logic [15:0] instruction,
    output logic [3:0] pc,
    output logic [3:0] fetch_addr,
    output logic fault,

    input logic sampled_bit,
    output logic [2:0] sample_pin,
    input logic serial_out_bit,
    output logic write_out,
    output logic write_oe,
    output logic [2:0] write_pin,
    output logic write_value,
    output logic side_write,
    output logic side_value,

    input logic tx_empty,
    input logic rx_full,
    output logic shift_in,
    output logic shift_out,
    output logic push_rx,
    output logic pull_tx
);

  logic [2:0] delay_ticks;
  logic [4:0] x;
  logic [3:0] next_pc;

  logic [2:0] opcode;
  logic [7:0] operand;
  logic [1:0] set_target;
  logic valid_set;
  logic valid_jmp;
  logic valid_wait;
  logic valid_in;
  logic valid_out;
  logic valid_push;
  logic valid_pull;
  logic branch_taken;
  logic valid_instruction;
  logic stalled;
  logic instruction_due;
  logic execute;

  always_comb begin
    opcode = instruction[15:13];
    operand = instruction[7:0];
    set_target = operand[7:6];

    valid_set = (opcode == 3'b000) && ((set_target < 2'd2 && operand[2:1] == 2'b00) || (set_target == 2'd2 && !operand[5]));
    valid_jmp = (opcode == 3'b001) && !operand[7] && (operand[5:4] == 2'b00);
    valid_wait = (opcode == 3'b010) && (operand[7:4] == 4'd0);
    valid_in = (opcode == 3'b011) && (operand[7:3] == 5'd0);
    valid_out = (opcode == 3'b100) && (operand[7:3] == 5'd0);
    valid_push = (opcode == 3'b101) && (operand == 8'd0);
    valid_pull = (opcode == 3'b110) && (operand == 8'd0);
    valid_instruction = valid_set || valid_jmp || valid_wait || valid_in || valid_out || valid_push || valid_pull;

    // select input pin independently of its sampled value
    sample_pin = valid_wait ? operand[3:1] : operand[2:0];
  end

  always_comb begin
    stalled = (valid_wait && sampled_bit != operand[0]) || (valid_push && rx_full) || (valid_pull && tx_empty);
    instruction_due = rst_n && !start && tick && (delay_ticks == 3'd0);
    execute = instruction_due && valid_instruction && !stalled;
    fault = instruction_due && !valid_instruction;

    // fetch slot zero on start and prefetch next slot on execution
    branch_taken = valid_jmp && (!operand[6] || x != 5'd0);
    next_pc = branch_taken ? operand[3:0] : pc + 4'd1;
    fetch_addr = (!rst_n || start) ? 4'd0 : (execute ? next_pc : pc);

    write_out = execute && ((valid_set && set_target == 2'd0) || valid_out);
    write_oe = execute && valid_set && (set_target == 2'd1);
    write_pin = valid_out ? operand[2:0] : operand[5:3];
    write_value = valid_out ? serial_out_bit : operand[0];
    side_write = execute && instruction[9];
    side_value = instruction[8];

    shift_in = execute && valid_in;
    shift_out = execute && valid_out;
    push_rx = execute && valid_push;
    pull_tx = execute && valid_pull;
  end

  always_ff @(posedge clk) begin
    if (!rst_n || start) begin
      pc <= 4'd0;
      delay_ticks <= 3'd0;
      x <= 5'd0;
    end

    else if (tick && delay_ticks != 3'd0) begin
      delay_ticks <= delay_ticks - 3'd1;
    end

    else if (execute) begin
      pc <= next_pc;
      delay_ticks <= instruction[12:10];

      if (valid_set && set_target == 2'd2) begin
        x <= operand[4:0];
      end

      else if (branch_taken && operand[6]) begin
        x <= x - 5'd1;
      end
    end
  end

endmodule
