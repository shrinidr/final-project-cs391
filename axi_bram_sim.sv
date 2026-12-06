`timescale 1ns / 1ps


module axi_bram_sim #(
    parameter int ADDR_W        = 20,   // byte address bits, 20 = 1 MB
    parameter int READ_LATENCY  = 1,    // cycles from AR handshake to RVALID
    parameter int WRITE_LATENCY = 1     // cycles from the W handshake to BVALID
) (
    input  logic              s_axi_aclk,
    input  logic              s_axi_aresetn,

    input  logic [ADDR_W-1:0] s_axi_araddr,
    input  logic [2:0]        s_axi_arprot,
    output logic              s_axi_arready,
    input  logic              s_axi_arvalid,

    input  logic [ADDR_W-1:0] s_axi_awaddr,
    input  logic [2:0]        s_axi_awprot,
    output logic              s_axi_awready,
    input  logic              s_axi_awvalid,

    input  logic              s_axi_bready,
    output logic [1:0]        s_axi_bresp,
    output logic              s_axi_bvalid,

    output logic [31:0]       s_axi_rdata,
    input  logic              s_axi_rready,
    output logic [1:0]        s_axi_rresp,
    output logic              s_axi_rvalid,

    input  logic [31:0]       s_axi_wdata,
    output logic              s_axi_wready,
    input  logic [3:0]        s_axi_wstrb,
    input  logic              s_axi_wvalid
);

    localparam int DEPTH_WORDS = 1 << (ADDR_W - 2);

    logic [31:0] mem [0:DEPTH_WORDS-1];

    assign s_axi_bresp = 2'b00;
    assign s_axi_rresp = 2'b00;

    // ------------------------------------------------------------------ read
    localparam logic [1:0] R_IDLE = 2'd0, R_WAIT = 2'd1, R_RESP = 2'd2;

    logic [1:0]  rstate;
    logic [15:0] rcnt;
    logic [ADDR_W-1:0] raddr_q;

    assign s_axi_arready = (rstate == R_IDLE) && s_axi_aresetn;
    assign s_axi_rvalid  = (rstate == R_RESP);

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            rstate      <= R_IDLE;
            rcnt        <= '0;
            s_axi_rdata <= '0;
        end else begin
            case (rstate)
                R_IDLE: if (s_axi_arvalid) begin
                    raddr_q <= s_axi_araddr;
                    rcnt    <= 16'(READ_LATENCY);
                    rstate  <= (READ_LATENCY <= 1) ? R_RESP : R_WAIT;
                    if (READ_LATENCY <= 1)
                        s_axi_rdata <= mem[s_axi_araddr[ADDR_W-1:2]];
                end
                R_WAIT: begin
                    if (rcnt > 16'd2) rcnt <= rcnt - 16'd1;
                    else begin
                        s_axi_rdata <= mem[raddr_q[ADDR_W-1:2]];
                        rstate      <= R_RESP;
                    end
                end
                R_RESP: if (s_axi_rready) rstate <= R_IDLE;
                default: rstate <= R_IDLE;
            endcase
        end
    end

    // ----------------------------------------------------------------- write
    localparam logic [1:0] W_IDLE = 2'd0, W_WAIT = 2'd1, W_RESP = 2'd2;

    logic [1:0]  wstate;
    logic [15:0] wcnt;

    // both VALIDs must be high before either READY is returned
    wire wr_go = s_axi_aresetn && (wstate == W_IDLE)
                 && s_axi_awvalid && s_axi_wvalid;

    assign s_axi_awready = wr_go;
    assign s_axi_wready  = wr_go;
    assign s_axi_bvalid  = (wstate == W_RESP);

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            wstate <= W_IDLE;
            wcnt   <= '0;
        end else begin
            case (wstate)
                W_IDLE: if (wr_go) begin
                    for (int b = 0; b < 4; b++)
                        if (s_axi_wstrb[b])
                            mem[s_axi_awaddr[ADDR_W-1:2]][8*b +: 8] <= s_axi_wdata[8*b +: 8];
                    wcnt   <= 16'(WRITE_LATENCY);
                    wstate <= (WRITE_LATENCY <= 1) ? W_RESP : W_WAIT;
                end
                W_WAIT: begin
                    if (wcnt > 16'd2) wcnt <= wcnt - 16'd1;
                    else              wstate <= W_RESP;
                end
                W_RESP: if (s_axi_bready) wstate <= W_IDLE;
                default: wstate <= W_IDLE;
            endcase
        end
    end

endmodule