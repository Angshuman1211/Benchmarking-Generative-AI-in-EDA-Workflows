`timescale 1ns / 1ps

// Datapath slice: a 32x32 register file and an ALU, wired together by a top
// module. Must be built as a hierarchy -- top module first, submodules after.
module regfile_alu_dp (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [4:0]  rs1,
    input  wire [4:0]  rs2,
    input  wire [4:0]  rd,
    input  wire        we,
    input  wire [3:0]  alu_op,
    input  wire        use_imm,
    input  wire [31:0] imm,
    output wire [31:0] result,
    output wire        zero,
    input  wire [4:0]  dbg_addr,
    output wire [31:0] dbg_data
);
    wire [31:0] op_a, op_b_reg;

    dp_regfile u_rf (
        .clk(clk), .rst_n(rst_n),
        .ra1(rs1), .ra2(rs2), .wa(rd), .we(we), .wd(result),
        .rd1(op_a), .rd2(op_b_reg),
        .dbg_addr(dbg_addr), .dbg_data(dbg_data)
    );

    wire [31:0] op_b = use_imm ? imm : op_b_reg;

    dp_alu u_alu (.a(op_a), .b(op_b), .op(alu_op), .y(result), .zero(zero));
endmodule


module dp_regfile (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [4:0]  ra1,
    input  wire [4:0]  ra2,
    input  wire [4:0]  wa,
    input  wire        we,
    input  wire [31:0] wd,
    output wire [31:0] rd1,
    output wire [31:0] rd2,
    input  wire [4:0]  dbg_addr,
    output wire [31:0] dbg_data
);
    reg [31:0] regs [0:31];
    integer k;

    assign rd1      = (ra1 == 5'd0)      ? 32'd0 : regs[ra1];
    assign rd2      = (ra2 == 5'd0)      ? 32'd0 : regs[ra2];
    assign dbg_data = (dbg_addr == 5'd0) ? 32'd0 : regs[dbg_addr];

    always @(posedge clk) begin
        if (!rst_n) begin
            for (k = 0; k < 32; k = k + 1) regs[k] <= 32'd0;
        end else if (we && wa != 5'd0) begin
            regs[wa] <= wd;
        end
    end
endmodule


module dp_alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  op,
    output wire [31:0] y,
    output wire        zero
);
    wire [4:0]         shamt = b[4:0];
    wire signed [31:0] a_s   = a;
    wire signed [31:0] b_s   = b;
    wire        [31:0] sra_r = a_s >>> shamt;
    wire               slt_r = (a_s < b_s);

    assign y = (op == 4'b0000) ? a + b :
               (op == 4'b0001) ? a - b :
               (op == 4'b0010) ? a << shamt :
               (op == 4'b0011) ? {31'b0, slt_r} :
               (op == 4'b0100) ? {31'b0, (a < b)} :
               (op == 4'b0101) ? a ^ b :
               (op == 4'b0110) ? a >> shamt :
               (op == 4'b0111) ? sra_r :
               (op == 4'b1000) ? a | b :
               (op == 4'b1001) ? a & b : 32'b0;

    assign zero = (y == 32'b0);
endmodule
