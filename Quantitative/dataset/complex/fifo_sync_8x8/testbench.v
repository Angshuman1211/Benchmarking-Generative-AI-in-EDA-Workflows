`timescale 1ns / 1ps

module fifo_sync_8x8_tb;
    reg clk = 0, rst_n = 0, wr_en = 0, rd_en = 0;
    reg  [7:0] din = 0;
    wire [7:0] dout;
    wire full, empty;
    wire [3:0] count;

    fifo_sync_8x8 dut (.clk(clk), .rst_n(rst_n), .wr_en(wr_en), .rd_en(rd_en),
                       .din(din), .dout(dout), .full(full), .empty(empty), .count(count));

    // Golden model. Both enables are qualified against the SAME pre-state,
    // exactly as the hardware does -- not applied sequentially.
    reg [7:0] q [0:7];
    integer   qh = 0, qt = 0, qn = 0;
    reg       m_full, m_empty, m_do_wr, m_do_rd;
    reg [7:0] exp_dout = 0;
    integer   i, errors = 0, ops = 0;
    reg [7:0] lfsr;

    always #5 clk = ~clk;

    // Drive one cycle with the current wr_en/rd_en/din, then check everything.
    task step;
        begin
            m_full  = (qn == 8);
            m_empty = (qn == 0);
            m_do_wr = wr_en && !m_full;
            m_do_rd = rd_en && !m_empty;

            if (m_do_rd) begin exp_dout = q[qh]; qh = (qh + 1) % 8; end
            if (m_do_wr) begin q[qt] = din;      qt = (qt + 1) % 8; end
            qn = qn + (m_do_wr ? 1 : 0) - (m_do_rd ? 1 : 0);

            @(posedge clk); #1;
            ops = ops + 1;

            if (m_do_rd && dout !== exp_dout) begin
                $display("FAIL dout: got %02h want %02h (op %0d)", dout, exp_dout, ops);
                errors = errors + 1;
            end
            if (count !== qn[3:0]) begin
                $display("FAIL count: got %0d want %0d (op %0d)", count, qn, ops);
                errors = errors + 1;
            end
            if (full !== (qn == 8)) begin
                $display("FAIL full: got %0b want %0b (op %0d)", full, (qn == 8), ops);
                errors = errors + 1;
            end
            if (empty !== (qn == 0)) begin
                $display("FAIL empty: got %0b want %0b (op %0d)", empty, (qn == 0), ops);
                errors = errors + 1;
            end
            @(negedge clk);
        end
    endtask

    initial begin
        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;
        if (count !== 4'd0 || empty !== 1'b1 || full !== 1'b0) begin
            $display("FAIL reset: count=%0d empty=%0b full=%0b", count, empty, full);
            errors = errors + 1;
        end

        // 1. fill past full (overflow must be dropped, not wrapped)
        for (i = 0; i < 11; i = i + 1) begin
            wr_en = 1; rd_en = 0; din = 8'h10 + i[7:0];
            step;
        end
        wr_en = 0;

        // 2. drain past empty (underflow must not corrupt)
        for (i = 0; i < 11; i = i + 1) begin
            wr_en = 0; rd_en = 1;
            step;
        end
        rd_en = 0;

        // 3. concurrent read+write at every occupancy, incl. full and empty
        for (i = 0; i < 6; i = i + 1) begin
            wr_en = 1; rd_en = 0; din = 8'hC0 + i[7:0]; step;
        end
        for (i = 0; i < 12; i = i + 1) begin
            wr_en = 1; rd_en = 1; din = 8'hD0 + i[7:0]; step;
        end

        // 4. randomized traffic
        lfsr = 8'hA5;
        for (i = 0; i < 300 && errors <= 5; i = i + 1) begin
            wr_en = lfsr[0];
            rd_en = lfsr[3];
            din   = lfsr;
            step;
            lfsr = {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
        end

        wr_en = 0; rd_en = 0;
        if (errors == 0) $display("PASS");
        else begin $display("FAIL: %0d errors over %0d ops", errors, ops); $fatal; end
        $finish;
    end
endmodule
