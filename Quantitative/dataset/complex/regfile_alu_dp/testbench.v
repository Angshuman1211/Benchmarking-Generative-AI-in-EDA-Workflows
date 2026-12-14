`timescale 1ns / 1ps

module regfile_alu_dp_tb;
    reg clk = 0, rst_n = 0, we = 0, use_imm = 0;
    reg  [4:0]  rs1 = 0, rs2 = 0, rd = 0, dbg_addr = 0;
    reg  [3:0]  alu_op = 0;
    reg  [31:0] imm = 0;
    wire [31:0] result, dbg_data;
    wire        zero;

    regfile_alu_dp dut (.clk(clk), .rst_n(rst_n), .rs1(rs1), .rs2(rs2), .rd(rd),
        .we(we), .alu_op(alu_op), .use_imm(use_imm), .imm(imm),
        .result(result), .zero(zero), .dbg_addr(dbg_addr), .dbg_data(dbg_data));

    reg [31:0] model [0:31];
    integer errors = 0, i, tested = 0;
    reg [31:0] exp_res, va, vb;

    always #5 clk = ~clk;

    function [31:0] alu_model(input [31:0] a, input [31:0] b, input [3:0] op);
        reg signed [31:0] a_s, b_s;
        begin
            a_s = a; b_s = b;
            case (op)
                4'b0000: alu_model = a + b;
                4'b0001: alu_model = a - b;
                4'b0010: alu_model = a << b[4:0];
                4'b0011: alu_model = {31'b0, (a_s < b_s)};
                4'b0100: alu_model = {31'b0, (a < b)};
                4'b0101: alu_model = a ^ b;
                4'b0110: alu_model = a >> b[4:0];
                4'b0111: alu_model = a_s >>> b[4:0];
                4'b1000: alu_model = a | b;
                4'b1001: alu_model = a & b;
                default: alu_model = 32'b0;
            endcase
        end
    endfunction

    // op: result = reg[r1] <alu_op> (use_imm ? imm : reg[r2]), written to reg[dest]
    task op_exec(input [4:0] r1, input [4:0] r2, input [4:0] dest,
                 input [3:0] o, input ui, input [31:0] im, input wr);
        begin
            @(negedge clk);
            rs1 = r1; rs2 = r2; rd = dest; alu_op = o; use_imm = ui; imm = im; we = wr;
            #1;
            va = (r1 == 0) ? 32'd0 : model[r1];
            vb = ui ? im : ((r2 == 0) ? 32'd0 : model[r2]);
            exp_res = alu_model(va, vb, o);
            tested = tested + 1;
            if (result !== exp_res) begin
                $display("FAIL result op=%04b a=%08h b=%08h got %08h want %08h",
                         o, va, vb, result, exp_res);
                errors = errors + 1;
            end
            if (zero !== (exp_res == 32'b0)) begin
                $display("FAIL zero op=%04b got %0b want %0b", o, zero, (exp_res == 32'b0));
                errors = errors + 1;
            end
            @(posedge clk); #1;
            if (wr && dest != 0) model[dest] = exp_res;
            we = 0;
        end
    endtask

    task chk_reg(input [4:0] r);
        begin
            dbg_addr = r; #1;
            if (dbg_data !== model[r]) begin
                $display("FAIL readback x%0d = %08h want %08h", r, dbg_data, model[r]);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        for (i = 0; i < 32; i = i + 1) model[i] = 32'd0;
        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;

        // x0 must read as zero and never be written
        op_exec(0, 0, 0, 4'b0000, 1, 32'hDEADBEEF, 1);
        chk_reg(0);
        if (model[0] !== 32'd0) begin $display("FAIL model x0"); errors = errors + 1; end

        // build up values through the immediate path
        op_exec(0, 0, 1, 4'b0000, 1, 32'h00000005, 1);
        op_exec(0, 0, 2, 4'b0000, 1, 32'h00000007, 1);
        op_exec(0, 0, 3, 4'b0000, 1, 32'h80000000, 1);
        op_exec(0, 0, 4, 4'b0000, 1, 32'hFFFFFFFF, 1);

        // register-register ops across the ALU
        for (i = 0; i <= 10 && errors <= 5; i = i + 1)
            op_exec(1, 2, 5 + i[4:0], i[3:0], 0, 32'd0, 1);

        // signed boundaries: SLT vs SLTU on 0x80000000 and 0xFFFFFFFF
        op_exec(3, 4, 20, 4'b0011, 0, 32'd0, 1);
        op_exec(3, 4, 21, 4'b0100, 0, 32'd0, 1);
        op_exec(4, 1, 22, 4'b0111, 0, 32'd0, 1);   // SRA of -1
        op_exec(4, 1, 23, 4'b0110, 0, 32'd0, 1);   // SRL of -1

        // we=0 must not write
        op_exec(1, 2, 24, 4'b0000, 0, 32'd0, 0);
        chk_reg(24);

        for (i = 0; i < 32 && errors <= 5; i = i + 1) chk_reg(i[4:0]);

        if (errors == 0) $display("PASS (%0d ops)", tested);
        else begin $display("FAIL: %0d errors over %0d ops", errors, tested); $fatal; end
        $finish;
    end
endmodule
