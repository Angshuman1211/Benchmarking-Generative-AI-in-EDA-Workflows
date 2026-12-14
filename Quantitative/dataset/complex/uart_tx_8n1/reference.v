`timescale 1ns / 1ps

module uart_tx_8n1 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       baud_tick,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx,
    output reg        busy
);
    localparam IDLE = 2'd0, START = 2'd1, DATA = 2'd2, STOP = 2'd3;

    reg [1:0] state;
    reg [7:0] shreg;
    reg [2:0] bitcnt;

    always @(posedge clk) begin
        if (!rst_n) begin
            state  <= IDLE;
            tx     <= 1'b1;
            busy   <= 1'b0;
            shreg  <= 8'd0;
            bitcnt <= 3'd0;
        end else begin
            case (state)
                IDLE: begin
                    tx <= 1'b1;
                    if (start) begin
                        shreg  <= data;
                        busy   <= 1'b1;
                        state  <= START;
                    end
                end
                START: if (baud_tick) begin
                    tx     <= 1'b0;
                    bitcnt <= 3'd0;
                    state  <= DATA;
                end
                DATA: if (baud_tick) begin
                    tx    <= shreg[0];
                    shreg <= {1'b0, shreg[7:1]};
                    if (bitcnt == 3'd7) state <= STOP;
                    else bitcnt <= bitcnt + 3'd1;
                end
                STOP: if (baud_tick) begin
                    tx    <= 1'b1;
                    busy  <= 1'b0;
                    state <= IDLE;
                end
            endcase
        end
    end
endmodule
