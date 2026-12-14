`timescale 1ns / 1ps

module uart_tx_8n1_tb;
    reg clk = 0, rst_n = 0, baud_tick = 0, start = 0;
    reg [7:0] data = 0;
    wire tx, busy;

    uart_tx_8n1 dut (.clk(clk), .rst_n(rst_n), .baud_tick(baud_tick),
                     .start(start), .data(data), .tx(tx), .busy(busy));

    integer errors = 0, i, b, frame;
    reg [7:0] payload;
    reg [7:0] test_vec [0:5];

    always #5 clk = ~clk;

    // one baud_tick every 4th cycle
    task tick;
        begin
            @(negedge clk); baud_tick = 1;
            @(negedge clk); baud_tick = 0;
            @(negedge clk);
            @(negedge clk);
        end
    endtask

    task send_and_check(input [7:0] val);
        begin
            // request
            @(negedge clk); data = val; start = 1;
            @(negedge clk); start = 0;
            if (busy !== 1'b1) begin
                $display("FAIL busy not asserted after start (val=%02h)", val);
                errors = errors + 1;
            end
            // start bit
            tick;
            if (tx !== 1'b0) begin
                $display("FAIL start bit: tx=%0b want 0 (val=%02h)", tx, val);
                errors = errors + 1;
            end
            // 8 data bits, LSB first
            for (b = 0; b < 8; b = b + 1) begin
                tick;
                if (tx !== val[b]) begin
                    $display("FAIL data bit %0d: tx=%0b want %0b (val=%02h)", b, tx, val[b], val);
                    errors = errors + 1;
                end
            end
            // stop bit
            tick;
            if (tx !== 1'b1) begin
                $display("FAIL stop bit: tx=%0b want 1 (val=%02h)", tx, val);
                errors = errors + 1;
            end
            if (busy !== 1'b0) begin
                $display("FAIL busy still high after stop (val=%02h)", val);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        test_vec[0] = 8'h00; test_vec[1] = 8'hFF; test_vec[2] = 8'hA5;
        test_vec[3] = 8'h5A; test_vec[4] = 8'h01; test_vec[5] = 8'h80;

        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;
        if (tx !== 1'b1 || busy !== 1'b0) begin
            $display("FAIL idle state: tx=%0b busy=%0b want 1/0", tx, busy);
            errors = errors + 1;
        end

        for (frame = 0; frame < 6 && errors <= 4; frame = frame + 1) begin
            payload = test_vec[frame];
            send_and_check(payload);
            // idle gap: tx must stay high and busy low
            tick;
            if (tx !== 1'b1 || busy !== 1'b0) begin
                $display("FAIL inter-frame idle: tx=%0b busy=%0b", tx, busy);
                errors = errors + 1;
            end
        end

        if (errors == 0) $display("PASS");
        else begin $display("FAIL: %0d errors", errors); $fatal; end
        $finish;
    end
endmodule
