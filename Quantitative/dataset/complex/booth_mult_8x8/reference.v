`timescale 1ns / 1ps

module booth_mult_8x8 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire signed [7:0] a,
    input  wire signed [7:0] b,
    output reg  signed [15:0] product,
    output reg         done
);
    // Booth radix-2: A (9-bit, one guard bit), Q (multiplier), Q_1 (appended bit)
    reg signed [8:0] A;
    reg        [7:0] Q;
    reg              Q_1;
    reg signed [8:0] M;
    reg        [3:0] cnt;
    reg              busy;

    reg signed [8:0] An;
    reg signed [8:0] Ash;   // An shifted right arithmetically
    reg        [7:0] Qsh;

    always @(posedge clk) begin
        if (!rst_n) begin
            A <= 9'sd0; Q <= 8'd0; Q_1 <= 1'b0; M <= 9'sd0;
            cnt <= 4'd0; busy <= 1'b0; done <= 1'b0; product <= 16'sd0;
        end else if (!busy) begin
            done <= 1'b0;
            if (start) begin
                A    <= 9'sd0;
                Q    <= b;
                Q_1  <= 1'b0;
                M    <= {a[7], a};
                cnt  <= 4'd0;
                busy <= 1'b1;
            end
        end else begin
            case ({Q[0], Q_1})
                2'b01:   An = A + M;
                2'b10:   An = A - M;
                default: An = A;
            endcase
            // arithmetic shift right of the 18-bit {A, Q, Q_1}
            Ash = {An[8], An[8:1]};
            Qsh = {An[0], Q[7:1]};

            A   <= Ash;
            Q   <= Qsh;
            Q_1 <= Q[0];

            if (cnt == 4'd7) begin
                busy    <= 1'b0;
                done    <= 1'b1;
                product <= {Ash[7:0], Qsh};
            end else begin
                cnt <= cnt + 4'd1;
            end
        end
    end
endmodule
