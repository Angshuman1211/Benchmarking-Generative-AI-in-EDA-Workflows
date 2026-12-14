`timescale 1ns / 1ps

// Single-cycle RV32I subset core. Top module FIRST, submodules after.
// Supports: ADD SUB AND OR XOR SLT SLTU SLL SRL SRA (R-type),
//           ADDI ANDI ORI XORI SLTI SLLI SRLI SRAI (I-type),
//           LW, SW, BEQ, BNE, JAL, LUI.
module riscv_core_rv32i (
    input  wire        clk,
    input  wire        rst_n,
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_data,
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire        dmem_we,
    input  wire [31:0] dmem_rdata,
    input  wire [4:0]  dbg_addr,
    output wire [31:0] dbg_data
);
    reg  [31:0] pc;
    wire [31:0] instr = imem_data;
    assign imem_addr = pc;

    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];
    wire [4:0] rd     = instr[11:7];
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'b0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    wire [3:0] alu_op;
    wire       reg_we, alu_src_imm, is_load, is_store, is_branch, is_jal, is_lui;

    rv_decode u_dec (
        .opcode(opcode), .funct3(funct3), .funct7(funct7),
        .alu_op(alu_op), .reg_we(reg_we), .alu_src_imm(alu_src_imm),
        .is_load(is_load), .is_store(is_store), .is_branch(is_branch),
        .is_jal(is_jal), .is_lui(is_lui)
    );

    wire [31:0] rdata1, rdata2, wb_data;

    rv_regfile u_rf (
        .clk(clk), .rst_n(rst_n), .ra1(rs1), .ra2(rs2),
        .wa(rd), .we(reg_we), .wd(wb_data),
        .rd1(rdata1), .rd2(rdata2),
        .dbg_addr(dbg_addr), .dbg_data(dbg_data)
    );

    wire [31:0] alu_b = alu_src_imm ? imm_i : rdata2;
    wire [31:0] alu_y;
    wire        alu_zero;

    rv_alu u_alu (.a(rdata1), .b(alu_b), .op(alu_op), .y(alu_y), .zero(alu_zero));

    assign dmem_addr  = rdata1 + (is_store ? imm_s : imm_i);
    assign dmem_wdata = rdata2;
    assign dmem_we    = is_store;

    assign wb_data = is_load ? dmem_rdata :
                     is_jal  ? (pc + 32'd4) :
                     is_lui  ? imm_u : alu_y;

    wire branch_taken = is_branch &&
                        ((funct3 == 3'b000 &&  alu_zero) ||
                         (funct3 == 3'b001 && !alu_zero));

    always @(posedge clk) begin
        if (!rst_n)            pc <= 32'd0;
        else if (is_jal)       pc <= pc + imm_j;
        else if (branch_taken) pc <= pc + imm_b;
        else                   pc <= pc + 32'd4;
    end
endmodule


module rv_decode (
    input  wire [6:0] opcode,
    input  wire [2:0] funct3,
    input  wire [6:0] funct7,
    output reg  [3:0] alu_op,
    output reg        reg_we,
    output reg        alu_src_imm,
    output reg        is_load,
    output reg        is_store,
    output reg        is_branch,
    output reg        is_jal,
    output reg        is_lui
);
    localparam ADD = 4'b0000, SUB = 4'b0001, SLL = 4'b0010, SLT = 4'b0011,
               SLTU= 4'b0100, XOR = 4'b0101, SRL = 4'b0110, SRA = 4'b0111,
               OR  = 4'b1000, AND = 4'b1001;

    always @(*) begin
        alu_op      = ADD;
        reg_we      = 1'b0;
        alu_src_imm = 1'b0;
        is_load     = 1'b0;
        is_store    = 1'b0;
        is_branch   = 1'b0;
        is_jal      = 1'b0;
        is_lui      = 1'b0;
        case (opcode)
            7'b0110011: begin                      // R-type
                reg_we = 1'b1;
                case (funct3)
                    3'b000: alu_op = funct7[5] ? SUB : ADD;
                    3'b001: alu_op = SLL;
                    3'b010: alu_op = SLT;
                    3'b011: alu_op = SLTU;
                    3'b100: alu_op = XOR;
                    3'b101: alu_op = funct7[5] ? SRA : SRL;
                    3'b110: alu_op = OR;
                    3'b111: alu_op = AND;
                endcase
            end
            7'b0010011: begin                      // I-type ALU
                reg_we      = 1'b1;
                alu_src_imm = 1'b1;
                case (funct3)
                    3'b000: alu_op = ADD;
                    3'b001: alu_op = SLL;
                    3'b010: alu_op = SLT;
                    3'b011: alu_op = SLTU;
                    3'b100: alu_op = XOR;
                    3'b101: alu_op = funct7[5] ? SRA : SRL;
                    3'b110: alu_op = OR;
                    3'b111: alu_op = AND;
                endcase
            end
            7'b0000011: begin reg_we = 1'b1; alu_src_imm = 1'b1; is_load = 1'b1; end
            7'b0100011: begin is_store = 1'b1; end
            7'b1100011: begin is_branch = 1'b1; alu_op = SUB; end
            7'b1101111: begin reg_we = 1'b1; is_jal = 1'b1; end
            7'b0110111: begin reg_we = 1'b1; is_lui = 1'b1; end
            default: ;   // unsupported opcode: defaults above leave it a no-op
        endcase
    end
endmodule


module rv_regfile (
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

    assign rd1      = (ra1 == 5'd0) ? 32'd0 : regs[ra1];
    assign rd2      = (ra2 == 5'd0) ? 32'd0 : regs[ra2];
    assign dbg_data = (dbg_addr == 5'd0) ? 32'd0 : regs[dbg_addr];

    always @(posedge clk) begin
        if (!rst_n) begin
            for (k = 0; k < 32; k = k + 1) regs[k] <= 32'd0;
        end else if (we && wa != 5'd0) begin
            regs[wa] <= wd;
        end
    end
endmodule


module rv_alu (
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
