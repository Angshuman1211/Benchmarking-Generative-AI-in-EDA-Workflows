`timescale 1ns / 1ps

// SPI master, mode 0 (CPOL=0, CPHA=0): sclk idles low, MOSI changes on the
// falling edge, MISO is sampled on the rising edge. MSB first.
module spi_master_mode0 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [7:0] data_in,
    input  wire       miso,
    output reg        sclk,
    output reg        mosi,
    output reg        cs_n,
    output reg  [7:0] data_out,
    output reg        busy,
    output reg        done
);
    localparam IDLE = 1'b0, XFER = 1'b1;
    localparam HALF = 2;            // clk cycles per sclk half-period

    reg        state;
    reg [7:0]  sh_out, sh_in;
    reg [2:0]  bitcnt;
    reg [1:0]  tick;

    always @(posedge clk) begin
        if (!rst_n) begin
            state    <= IDLE;
            sclk     <= 1'b0;
            mosi     <= 1'b0;
            cs_n     <= 1'b1;
            data_out <= 8'd0;
            busy     <= 1'b0;
            done     <= 1'b0;
            sh_out   <= 8'd0;
            sh_in    <= 8'd0;
            bitcnt   <= 3'd0;
            tick     <= 2'd0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    sclk <= 1'b0;
                    cs_n <= 1'b1;
                    if (start) begin
                        sh_out <= data_in;
                        mosi   <= data_in[7];
                        cs_n   <= 1'b0;
                        busy   <= 1'b1;
                        bitcnt <= 3'd0;
                        tick   <= 2'd0;
                        state  <= XFER;
                    end
                end
                XFER: begin
                    if (tick == HALF - 1) begin
                        tick <= 2'd0;
                        if (!sclk) begin
                            sclk  <= 1'b1;                   // rising: sample
                            sh_in <= {sh_in[6:0], miso};
                        end else begin
                            sclk <= 1'b0;                    // falling: shift
                            if (bitcnt == 3'd7) begin
                                cs_n     <= 1'b1;
                                busy     <= 1'b0;
                                done     <= 1'b1;
                                data_out <= sh_in;
                                state    <= IDLE;
                            end else begin
                                bitcnt <= bitcnt + 3'd1;
                                sh_out <= {sh_out[6:0], 1'b0};
                                mosi   <= sh_out[6];
                            end
                        end
                    end else begin
                        tick <= tick + 2'd1;
                    end
                end
            endcase
        end
    end
endmodule
