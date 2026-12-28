// Fetches one 9-bit coefficient (two byte reads, low byte first, same addresses
// as V16) and reduces it mod Zc with one subtractor over 8 clocks.
module v17_coefficient_unit (
    input wire clk, input wire rst_n,
    input wire invalidate,              // edge index is changing
    input wire lookup,                  // current edge needs a coefficient
    input wire [8:0] index, input wire [2:0] i_ls, input wire [9:0] zc,
    output reg ready, output reg [8:0] shift, output reg fault,
    output wire req_valid, input wire req_ready, output wire [17:0] req_addr,
    input wire resp_valid, input wire [7:0] resp_rdata
);
localparam IDLE=3'd0, ISSUE0=3'd1, WAIT0=3'd2, ISSUE1=3'd3, WAIT1=3'd4, REDUCE=3'd5;
reg [2:0] state;
reg [2:0] count;
reg [7:0] low;
assign req_valid = (state == ISSUE0) || (state == ISSUE1);
assign req_addr = {5'b11001, index, i_ls, state == ISSUE1};
// Remainder stays below Zc, so {shift,bit} < 2*Zc and one subtraction is enough.
wire [9:0] trial = {shift, low[7]};
wire [10:0] diff = {1'b0, trial} - {1'b0, zc};
always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
        state <= IDLE; ready <= 1'b0; fault <= 1'b0;
    end else begin
        if (invalidate) ready <= 1'b0;
        case (state)
            IDLE:   if (lookup && !ready && !fault) state <= ISSUE0;
            ISSUE0: if (req_ready) state <= WAIT0;
            WAIT0:  if (resp_valid) state <= ISSUE1;
            ISSUE1: if (req_ready) state <= WAIT1;
            WAIT1:  if (resp_valid) begin
                        if (resp_rdata[7:1] != 0) begin fault <= 1'b1; state <= IDLE; end
                        else state <= REDUCE;
                    end
            REDUCE: if (count == 3'd7) begin ready <= 1'b1; state <= IDLE; end
            default: state <= IDLE;
        endcase
    end
always @(posedge clk) begin
    if (state == WAIT0 && resp_valid) low <= resp_rdata;
    else if (state == REDUCE) low <= {low[6:0], 1'b0};
    if (state == WAIT1) begin
        count <= 3'd0;
        shift <= {8'd0, resp_rdata[0]};
    end else if (state == REDUCE) begin
        count <= count + 3'd1;
        shift <= diff[10] ? trial[8:0] : diff[8:0];
    end
end
endmodule
