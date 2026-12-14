`timescale 1ns / 1ps

module alu_rv32i (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  alu_op,
    output wire [31:0] result,
    output wire        zero
);
    localparam OP_ADD  = 4'b0000, OP_SUB  = 4'b0001, OP_SLL = 4'b0010,
               OP_SLT  = 4'b0011, OP_SLTU = 4'b0100, OP_XOR = 4'b0101,
               OP_SRL  = 4'b0110, OP_SRA  = 4'b0111, OP_OR  = 4'b1000,
               OP_AND  = 4'b1001;

    wire [4:0] shamt = b[4:0];

    // Signed operations are computed in their own signed context. Inlining them
    // in the conditional chain below would make the whole expression unsigned
    // (Verilog-2001 6.3.1: one unsigned operand makes the result unsigned), which
    // silently degrades >>> to a logical shift and the comparison to unsigned.
    wire signed [31:0] a_s = a;
    wire signed [31:0] b_s = b;
    wire        [31:0] sra_res = a_s >>> shamt;
    wire               slt_res = (a_s < b_s);

    assign result =
        (alu_op == OP_ADD)  ? a + b :
        (alu_op == OP_SUB)  ? a - b :
        (alu_op == OP_SLL)  ? a << shamt :
        (alu_op == OP_SLT)  ? {31'b0, slt_res} :
        (alu_op == OP_SLTU) ? {31'b0, (a < b)} :
        (alu_op == OP_XOR)  ? a ^ b :
        (alu_op == OP_SRL)  ? a >> shamt :
        (alu_op == OP_SRA)  ? sra_res :
        (alu_op == OP_OR)   ? a | b :
        (alu_op == OP_AND)  ? a & b : 32'b0;

    assign zero = (result == 32'b0);
endmodule
