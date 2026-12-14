`timescale 1ns / 1ps

// Direct-mapped, write-through, write-allocate cache: 4 lines x 1 byte.
// addr[1:0] = index, addr[7:2] = tag. Talks to a memory with a req/ready
// handshake. cpu_ready is a single-cycle completion pulse.
module cache_dm_16x4 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       cpu_req,
    input  wire       cpu_we,
    input  wire [7:0] cpu_addr,
    input  wire [7:0] cpu_wdata,
    output reg  [7:0] cpu_rdata,
    output reg        cpu_ready,
    output reg        cpu_hit,
    output reg        mem_req,
    output reg        mem_we,
    output reg  [7:0] mem_addr,
    output reg  [7:0] mem_wdata,
    input  wire [7:0] mem_rdata,
    input  wire       mem_ready
);
    localparam IDLE = 2'd0, FILL = 2'd1, WRITE = 2'd2;

    reg [7:0] data  [0:3];
    reg [5:0] tag   [0:3];
    reg       valid [0:3];

    reg [1:0] state;
    reg [1:0] idx_q;
    reg [5:0] tag_q;

    wire [1:0] idx    = cpu_addr[1:0];
    wire [5:0] tg     = cpu_addr[7:2];
    wire       is_hit = valid[idx] && (tag[idx] == tg);

    integer k;

    always @(posedge clk) begin
        if (!rst_n) begin
            state     <= IDLE;
            cpu_ready <= 1'b0;
            cpu_hit   <= 1'b0;
            cpu_rdata <= 8'd0;
            mem_req   <= 1'b0;
            mem_we    <= 1'b0;
            mem_addr  <= 8'd0;
            mem_wdata <= 8'd0;
            for (k = 0; k < 4; k = k + 1) begin
                valid[k] <= 1'b0;
                tag[k]   <= 6'd0;
                data[k]  <= 8'd0;
            end
        end else begin
            cpu_ready <= 1'b0;
            case (state)
                IDLE: begin
                    if (cpu_req) begin
                        idx_q   <= idx;
                        tag_q   <= tg;
                        cpu_hit <= is_hit;
                        if (!cpu_we && is_hit) begin
                            cpu_rdata <= data[idx];
                            cpu_ready <= 1'b1;        // read hit: 1 cycle
                        end else if (!cpu_we) begin
                            mem_req  <= 1'b1;         // read miss: fetch
                            mem_we   <= 1'b0;
                            mem_addr <= cpu_addr;
                            state    <= FILL;
                        end else begin
                            mem_req   <= 1'b1;        // write: write through
                            mem_we    <= 1'b1;
                            mem_addr  <= cpu_addr;
                            mem_wdata <= cpu_wdata;
                            data[idx]  <= cpu_wdata;  // write-allocate
                            tag[idx]   <= tg;
                            valid[idx] <= 1'b1;
                            state     <= WRITE;
                        end
                    end
                end
                FILL: if (mem_ready) begin
                    mem_req          <= 1'b0;
                    data[idx_q]      <= mem_rdata;
                    tag[idx_q]       <= tag_q;
                    valid[idx_q]     <= 1'b1;
                    cpu_rdata        <= mem_rdata;
                    cpu_ready        <= 1'b1;
                    state            <= IDLE;
                end
                WRITE: if (mem_ready) begin
                    mem_req   <= 1'b0;
                    mem_we    <= 1'b0;
                    cpu_ready <= 1'b1;
                    state     <= IDLE;
                end
                default: state <= IDLE;   // unreachable encoding recovers
            endcase
        end
    end
endmodule
