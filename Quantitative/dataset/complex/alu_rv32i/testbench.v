`timescale 1ns / 1ps

module alu_rv32i_tb;
    reg  [31:0] a, b;
    reg  [3:0]  alu_op;
    wire [31:0] result;
    wire        zero;

    alu_rv32i dut (.a(a), .b(b), .alu_op(alu_op), .result(result), .zero(zero));

    integer errors = 0, i, op, tested = 0;
    reg [31:0] exp;
    reg [31:0] lfsr_a, lfsr_b;
    reg [31:0] corners [0:7];

    task check;
        begin
            #1;
            tested = tested + 1;
            case (alu_op)
                4'b0000: exp = a + b;
                4'b0001: exp = a - b;
                4'b0010: exp = a << b[4:0];
                4'b0011: exp = {31'b0, ($signed(a) <  $signed(b))};
                4'b0100: exp = {31'b0, (a < b)};
                4'b0101: exp = a ^ b;
                4'b0110: exp = a >> b[4:0];
                4'b0111: exp = $signed(a) >>> b[4:0];
                4'b1000: exp = a | b;
                4'b1001: exp = a & b;
                default: exp = 32'b0;
            endcase
            if (result !== exp) begin
                $display("FAIL op=%04b a=%08h b=%08h got %08h want %08h", alu_op, a, b, result, exp);
                errors = errors + 1;
            end
            if (zero !== (exp == 32'b0)) begin
                $display("FAIL zero op=%04b a=%08h b=%08h got %0b want %0b", alu_op, a, b, zero, (exp == 32'b0));
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        corners[0] = 32'h00000000; corners[1] = 32'hFFFFFFFF;
        corners[2] = 32'h80000000; corners[3] = 32'h7FFFFFFF;
        corners[4] = 32'h00000001; corners[5] = 32'hFFFFFFFE;
        corners[6] = 32'h0000001F; corners[7] = 32'hDEADBEEF;

        // every opcode against every corner pair: sign boundaries, shift-by-31,
        // shift-by-0, and the SRA/SRL distinction on a negative value
        for (op = 0; op <= 10 && errors <= 6; op = op + 1)
            for (i = 0; i < 64 && errors <= 6; i = i + 1) begin
                alu_op = op[3:0];
                a = corners[i / 8];
                b = corners[i % 8];
                check;
            end

        // randomized
        lfsr_a = 32'h12345678; lfsr_b = 32'h9ABCDEF0;
        for (i = 0; i < 2000 && errors <= 6; i = i + 1) begin
            alu_op = i[3:0] % 11;
            a = lfsr_a; b = lfsr_b;
            check;
            lfsr_a = {lfsr_a[30:0], lfsr_a[31] ^ lfsr_a[21] ^ lfsr_a[1] ^ lfsr_a[0]};
            lfsr_b = {lfsr_b[30:0], lfsr_b[31] ^ lfsr_b[21] ^ lfsr_b[1] ^ lfsr_b[0]};
        end

        if (errors == 0) $display("PASS (%0d vectors)", tested);
        else begin $display("FAIL: %0d errors over %0d vectors", errors, tested); $fatal; end
        $finish;
    end
endmodule
