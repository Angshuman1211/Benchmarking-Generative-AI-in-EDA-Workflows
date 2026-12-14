`timescale 1ns / 1ps

module booth_mult_8x8_tb;
    reg clk = 0, rst_n = 0, start = 0;
    reg  signed [7:0] a = 0, b = 0;
    wire signed [15:0] product;
    wire done;

    booth_mult_8x8 dut (.clk(clk), .rst_n(rst_n), .start(start),
                        .a(a), .b(b), .product(product), .done(done));

    integer errors = 0, ia, ib, cycles, tested = 0;
    reg signed [15:0] expected;

    always #5 clk = ~clk;

    task run_one(input signed [7:0] va, input signed [7:0] vb);
        begin
            expected = va * vb;
            @(negedge clk); a = va; b = vb; start = 1;
            @(negedge clk); start = 0;
            cycles = 0;
            while (done !== 1'b1 && cycles < 40) begin
                @(negedge clk); cycles = cycles + 1;
            end
            tested = tested + 1;
            if (done !== 1'b1) begin
                $display("FAIL timeout: %0d * %0d never asserted done", va, vb);
                errors = errors + 1;
            end else if (product !== expected) begin
                $display("FAIL %0d * %0d = %0d, want %0d", va, vb, product, expected);
                errors = errors + 1;
            end
            @(negedge clk);
        end
    endtask

    initial begin
        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;

        // corners first: signs, zero, and the -128 asymmetry
        run_one(  8'sd0,   8'sd0);
        run_one(  8'sd1,   8'sd1);
        run_one( -8'sd1,   8'sd1);
        run_one(  8'sd1,  -8'sd1);
        run_one( -8'sd1,  -8'sd1);
        run_one(-8'sd128, 8'sd1);
        run_one(-8'sd128,-8'sd1);
        run_one(-8'sd128,-8'sd128);
        run_one( 8'sd127, 8'sd127);
        run_one( 8'sd127,-8'sd128);

        // exhaustive sweep over a coarse grid of the full signed range
        for (ia = -128; ia < 128 && errors <= 4; ia = ia + 7)
            for (ib = -128; ib < 128 && errors <= 4; ib = ib + 11)
                run_one(ia[7:0], ib[7:0]);

        if (errors == 0) $display("PASS (%0d products verified)", tested);
        else begin $display("FAIL: %0d errors over %0d products", errors, tested); $fatal; end
        $finish;
    end
endmodule
