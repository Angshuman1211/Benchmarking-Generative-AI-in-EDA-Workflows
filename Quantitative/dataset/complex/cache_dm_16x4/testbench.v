`timescale 1ns / 1ps

module cache_dm_16x4_tb;
    reg clk = 0, rst_n = 0, cpu_req = 0, cpu_we = 0;
    reg  [7:0] cpu_addr = 0, cpu_wdata = 0;
    wire [7:0] cpu_rdata;
    wire cpu_ready, cpu_hit;
    wire mem_req, mem_we;
    wire [7:0] mem_addr, mem_wdata;
    reg  [7:0] mem_rdata = 0;
    reg        mem_ready = 0;

    cache_dm_16x4 dut (.clk(clk), .rst_n(rst_n), .cpu_req(cpu_req), .cpu_we(cpu_we),
        .cpu_addr(cpu_addr), .cpu_wdata(cpu_wdata), .cpu_rdata(cpu_rdata),
        .cpu_ready(cpu_ready), .cpu_hit(cpu_hit), .mem_req(mem_req), .mem_we(mem_we),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ready(mem_ready));

    // backing memory with 2-cycle latency
    reg [7:0] mem [0:255];
    integer lat = 0;
    always @(posedge clk) begin
        if (!rst_n) begin mem_ready <= 0; lat <= 0; end
        else if (mem_req && !mem_ready) begin
            if (lat == 2) begin
                mem_ready <= 1;
                if (mem_we) mem[mem_addr] <= mem_wdata;
                else mem_rdata <= mem[mem_addr];
                lat <= 0;
            end else lat <= lat + 1;
        end else begin mem_ready <= 0; lat <= 0; end
    end

    integer errors = 0, i, guard, tested = 0;
    reg [7:0] shadow [0:255];
    // TB-side mirror of the tag/valid arrays, so hit/miss is predicted exactly
    // on random traffic rather than waived.
    reg [5:0] t_tag   [0:3];
    reg       t_valid [0:3];
    reg       exp_hit;
    reg [1:0] t_idx;
    reg [5:0] t_tg;

    always #5 clk = ~clk;

    // exp_h may be 1'bx to mean "derive it from the TB model"
    task do_op(input we, input [7:0] ad, input [7:0] wd, input exp_h);
        begin
            t_idx = ad[1:0]; t_tg = ad[7:2];
            exp_hit = (exp_h === 1'bx) ? (t_valid[t_idx] && (t_tag[t_idx] == t_tg)) : exp_h;
            @(negedge clk); cpu_req = 1; cpu_we = we; cpu_addr = ad; cpu_wdata = wd;
            @(negedge clk); cpu_req = 0;
            guard = 0;
            while (cpu_ready !== 1'b1 && guard < 50) begin @(negedge clk); guard = guard + 1; end
            tested = tested + 1;
            if (cpu_ready !== 1'b1) begin
                $display("FAIL timeout %s addr=%02h", we ? "WR" : "RD", ad);
                errors = errors + 1;
            end else begin
                if (cpu_hit !== exp_hit) begin
                    $display("FAIL hit %s addr=%02h got %0b want %0b", we?"WR":"RD", ad, cpu_hit, exp_hit);
                    errors = errors + 1;
                end
                if (!we && cpu_rdata !== shadow[ad]) begin
                    $display("FAIL rdata addr=%02h got %02h want %02h", ad, cpu_rdata, shadow[ad]);
                    errors = errors + 1;
                end
                if (we) shadow[ad] = wd;
                // both a read miss (fill) and any write (allocate) make the
                // line resident under this tag
                t_valid[t_idx] = 1'b1;
                t_tag[t_idx]   = t_tg;
            end
            @(negedge clk);
        end
    endtask

    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            mem[i]    = i[7:0] ^ 8'h5A;
            shadow[i] = i[7:0] ^ 8'h5A;
        end
        for (i = 0; i < 4; i = i + 1) begin t_valid[i] = 1'b0; t_tag[i] = 6'd0; end

        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;

        // cold reads: all miss
        do_op(0, 8'h00, 8'h00, 0);
        do_op(0, 8'h01, 8'h00, 0);
        do_op(0, 8'h02, 8'h00, 0);
        do_op(0, 8'h03, 8'h00, 0);
        // same lines again: all hit
        do_op(0, 8'h00, 8'h00, 1);
        do_op(0, 8'h01, 8'h00, 1);
        do_op(0, 8'h02, 8'h00, 1);
        do_op(0, 8'h03, 8'h00, 1);
        // conflict: addr 0x04 has index 0, different tag -> evicts 0x00
        do_op(0, 8'h04, 8'h00, 0);
        do_op(0, 8'h04, 8'h00, 1);
        do_op(0, 8'h00, 8'h00, 0);   // 0x00 was evicted
        // write-through + allocate, then read back as a hit
        do_op(1, 8'h08, 8'hC7, 0);
        do_op(0, 8'h08, 8'h00, 1);
        if (mem[8] !== 8'hC7) begin
            $display("FAIL write-through: mem[8]=%02h want C7", mem[8]); errors = errors + 1;
        end
        // write to a line already resident -> write hit
        do_op(1, 8'h08, 8'h3B, 1);
        do_op(0, 8'h08, 8'h00, 1);
        if (mem[8] !== 8'h3B) begin
            $display("FAIL write-through 2: mem[8]=%02h want 3B", mem[8]); errors = errors + 1;
        end

        // randomized traffic against the shadow copy
        for (i = 0; i < 120 && errors <= 4; i = i + 1) begin
            do_op(i[2:0] == 3'd5, {6'd0, i[1:0]} + ((i % 7) << 2), i[7:0], 1'bx);
        end

        if (errors == 0) $display("PASS (%0d ops)", tested);
        else begin $display("FAIL: %0d errors over %0d ops", errors, tested); $fatal; end
        $finish;
    end
endmodule
