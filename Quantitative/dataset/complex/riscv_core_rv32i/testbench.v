`timescale 1ns / 1ps

module riscv_core_rv32i_tb;
    reg clk = 0, rst_n = 0;
    wire [31:0] imem_addr, dmem_addr, dmem_wdata;
    wire        dmem_we;
    reg  [31:0] imem [0:63];
    reg  [31:0] dmem [0:63];
    reg  [4:0]  dbg_addr = 0;
    wire [31:0] dbg_data;

    wire [31:0] imem_data  = imem[imem_addr[7:2]];
    wire [31:0] dmem_rdata = dmem[dmem_addr[7:2]];

    riscv_core_rv32i dut (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_data(imem_data),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_we(dmem_we),
        .dmem_rdata(dmem_rdata), .dbg_addr(dbg_addr), .dbg_data(dbg_data)
    );

    integer errors = 0, i;

    always #5 clk = ~clk;

    always @(posedge clk) if (rst_n && dmem_we) dmem[dmem_addr[7:2]] <= dmem_wdata;

    task chk(input [4:0] r, input [31:0] want);
        begin
            dbg_addr = r; #1;
            if (dbg_data !== want) begin
                $display("FAIL x%0d = %08h, want %08h", r, dbg_data, want);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        for (i = 0; i < 64; i = i + 1) begin imem[i] = 32'h00000013; dmem[i] = 32'd0; end
        imem[0] = 32'h00500093;   // addi x1,x0,5
        imem[1] = 32'h00700113;   // addi x2,x0,7
        imem[2] = 32'h002081b3;   // add  x3,x1,x2
        imem[3] = 32'h40110233;   // sub  x4,x2,x1
        imem[4] = 32'h0020f2b3;   // and  x5,x1,x2
        imem[5] = 32'h0020e333;   // or   x6,x1,x2
        imem[6] = 32'h0020c3b3;   // xor  x7,x1,x2
        imem[7] = 32'h0020a433;   // slt  x8,x1,x2
        imem[8] = 32'h00209493;   // slli x9,x1,2
        imem[9] = 32'h00115513;   // srli x10,x2,1
        imem[10] = 32'h123455b7;   // lui  x11,0x12345
        imem[11] = 32'hffd00613;   // addi x12,x0,-3
        imem[12] = 32'h40165693;   // srai x13,x12,1
        imem[13] = 32'h00163713;   // sltiu x14,x12,1
        imem[14] = 32'h00302823;   // sw   x3,16(x0)
        imem[15] = 32'h01002783;   // lw   x15,16(x0)
        imem[16] = 32'h00108463;   // beq  x1,x1,+8
        imem[17] = 32'h06300813;   // addi x16,x0,99
        imem[18] = 32'h02a00893;   // addi x17,x0,42
        imem[19] = 32'h00209463;   // bne  x1,x2,+8
        imem[20] = 32'h05800913;   // addi x18,x0,88
        imem[21] = 32'h008009ef;   // jal  x19,+8
        imem[22] = 32'h04d00a13;   // addi x20,x0,77
        imem[23] = 32'h03700a93;   // addi x21,x0,55
        imem[24] = 32'h07b00013;   // addi x0,x0,123
        imem[25] = 32'h00100b13;   // addi x22,x0,1

        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;

        for (i = 0; i < 32; i = i + 1) @(posedge clk);
        @(negedge clk);

        chk(0, 32'h00000000);
        chk(1, 32'h00000005);
        chk(2, 32'h00000007);
        chk(3, 32'h0000000c);
        chk(4, 32'h00000002);
        chk(5, 32'h00000005);
        chk(6, 32'h00000007);
        chk(7, 32'h00000002);
        chk(8, 32'h00000001);
        chk(9, 32'h00000014);
        chk(10, 32'h00000003);
        chk(11, 32'h12345000);
        chk(12, 32'hfffffffd);
        chk(13, 32'hfffffffe);
        chk(14, 32'h00000000);
        chk(15, 32'h0000000c);
        chk(16, 32'h00000000);
        chk(17, 32'h0000002a);
        chk(18, 32'h00000000);
        chk(19, 32'h00000058);
        chk(20, 32'h00000000);
        chk(21, 32'h00000037);
        chk(22, 32'h00000001);
        chk(23, 32'h00000000);
        chk(24, 32'h00000000);
        chk(25, 32'h00000000);
        chk(26, 32'h00000000);
        chk(27, 32'h00000000);
        chk(28, 32'h00000000);
        chk(29, 32'h00000000);
        chk(30, 32'h00000000);
        chk(31, 32'h00000000);

        if (dmem[4] !== 32'h0000000c) begin
            $display("FAIL dmem[%0d]=%08h want %08h", 4, dmem[4], 32'h0000000c);
            errors = errors + 1;
        end

        if (errors == 0) $display("PASS");
        else begin $display("FAIL: %0d errors", errors); $fatal; end
        $finish;
    end
endmodule
