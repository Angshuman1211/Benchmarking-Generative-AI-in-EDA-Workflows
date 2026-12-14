`timescale 1ns / 1ps

module spi_master_mode0_tb;
    reg clk = 0, rst_n = 0, start = 0;
    reg [7:0] data_in = 0;
    wire sclk, mosi, cs_n, busy, done;
    wire [7:0] data_out;

    // Slave model: shifts out slave_tx MSB-first on falling edges, captures
    // mosi on rising edges. Independent of the DUT's internals.
    reg [7:0] slave_tx = 8'h00;
    reg [7:0] slave_sh = 8'h00;
    reg [7:0] slave_rx = 8'h00;
    reg [3:0] slave_bits = 0;
    wire miso = slave_sh[7];

    spi_master_mode0 dut (.clk(clk), .rst_n(rst_n), .start(start), .data_in(data_in),
                          .miso(miso), .sclk(sclk), .mosi(mosi), .cs_n(cs_n),
                          .data_out(data_out), .busy(busy), .done(done));

    integer errors = 0, i, guard, tested = 0;
    reg [7:0] vec_m [0:5];
    reg [7:0] vec_s [0:5];

    always #5 clk = ~clk;

    always @(posedge sclk) if (!cs_n) begin
        slave_rx   <= {slave_rx[6:0], mosi};
        slave_bits <= slave_bits + 1;
    end
    always @(negedge sclk) if (!cs_n) slave_sh <= {slave_sh[6:0], 1'b0};

    task xfer(input [7:0] mval, input [7:0] sval);
        begin
            slave_tx = sval; slave_sh = sval; slave_rx = 0; slave_bits = 0;
            @(negedge clk); data_in = mval; start = 1;
            @(negedge clk); start = 0;
            if (busy !== 1'b1) begin
                $display("FAIL busy not set after start"); errors = errors + 1;
            end
            guard = 0;
            while (done !== 1'b1 && guard < 200) begin @(negedge clk); guard = guard + 1; end
            tested = tested + 1;
            if (done !== 1'b1) begin
                $display("FAIL timeout m=%02h s=%02h", mval, sval); errors = errors + 1;
            end else begin
                if (data_out !== sval) begin
                    $display("FAIL miso capture: got %02h want %02h", data_out, sval);
                    errors = errors + 1;
                end
                if (slave_rx !== mval) begin
                    $display("FAIL mosi shift: slave saw %02h want %02h", slave_rx, mval);
                    errors = errors + 1;
                end
                if (slave_bits !== 8) begin
                    $display("FAIL sclk pulses: %0d want 8", slave_bits);
                    errors = errors + 1;
                end
                if (cs_n !== 1'b1) begin
                    $display("FAIL cs_n not released"); errors = errors + 1;
                end
            end
            @(negedge clk);
        end
    endtask

    initial begin
        vec_m[0]=8'hA5; vec_s[0]=8'h3C;
        vec_m[1]=8'h00; vec_s[1]=8'hFF;
        vec_m[2]=8'hFF; vec_s[2]=8'h00;
        vec_m[3]=8'h01; vec_s[3]=8'h80;
        vec_m[4]=8'h80; vec_s[4]=8'h01;
        vec_m[5]=8'h5A; vec_s[5]=8'hC3;

        rst_n = 0; @(posedge clk); @(posedge clk); @(negedge clk); rst_n = 1;
        if (sclk !== 1'b0 || cs_n !== 1'b1 || busy !== 1'b0) begin
            $display("FAIL idle: sclk=%0b cs_n=%0b busy=%0b", sclk, cs_n, busy);
            errors = errors + 1;
        end

        for (i = 0; i < 6 && errors <= 4; i = i + 1) xfer(vec_m[i], vec_s[i]);

        if (errors == 0) $display("PASS (%0d transfers)", tested);
        else begin $display("FAIL: %0d errors over %0d transfers", errors, tested); $fatal; end
        $finish;
    end
endmodule
