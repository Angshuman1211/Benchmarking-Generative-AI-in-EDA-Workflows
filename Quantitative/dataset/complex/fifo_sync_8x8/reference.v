`timescale 1ns / 1ps

module fifo_sync_8x8 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       wr_en,
    input  wire       rd_en,
    input  wire [7:0] din,
    output reg  [7:0] dout,
    output wire       full,
    output wire       empty,
    output reg  [3:0] count
);
    reg [7:0] mem [0:7];
    reg [2:0] wptr, rptr;

    assign full  = (count == 4'd8);
    assign empty = (count == 4'd0);

    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    always @(posedge clk) begin
        if (!rst_n) begin
            wptr  <= 3'd0;
            rptr  <= 3'd0;
            count <= 4'd0;
            dout  <= 8'd0;
        end else begin
            if (do_wr) begin
                mem[wptr] <= din;
                wptr <= wptr + 3'd1;
            end
            if (do_rd) begin
                dout <= mem[rptr];
                rptr <= rptr + 3'd1;
            end
            case ({do_wr, do_rd})
                2'b10:   count <= count + 4'd1;
                2'b01:   count <= count - 4'd1;
                default: count <= count;
            endcase
        end
    end
endmodule
