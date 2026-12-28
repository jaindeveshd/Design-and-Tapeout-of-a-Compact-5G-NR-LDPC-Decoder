`timescale 1ns/1ps
// V17 all-on-chip-control decoder core.
// Same pins, host byte protocol, register map and memory protocol as V16.
//  1. Host bytes reach the registers directly (no internal 32-bit AXI bus).
//  2. One copy of BG, Zc, iteration limit, edge index, lift counter and layer.
//  3. One address generator, used in turn by load, clear, layer, syndrome, output.
//  4. Data registers that are always written before use have no reset.
module ldpc_v16_packet_top (
    input wire aclk, input wire aresetn,
    output wire mem_valid, output wire [1:0] mem_phase, output wire [7:0] mem_tx,
    input wire [7:0] mem_rx, input wire mem_ack,
    input wire [7:0] host_rx_data, input wire host_rx_valid, output wire host_rx_ready,
    output wire [7:0] host_tx_data, output wire host_tx_valid, input wire host_tx_ready
);
wire clk = aclk, rst_n = aresetn;

// ---------------- configuration and status (host visible) ----------------
reg bg; reg [9:0] zc; reg [7:0] max_iter;
reg [14:0] loaded_count, output_count; reg [7:0] iteration;
reg done, success, limit, error;

// ---------------- engine state ----------------
localparam E_IDLE=4'd0, E_LOAD=4'd1, E_CLEAR=4'd2, L_READ=4'd3, L_RELOAD=4'd4,
           L_WRITE=4'd5, S_READ=4'd6, O_READ=4'd7, O_SEND=4'd8;
reg [3:0] state;
reg [9:0] idx;            // column while loading/output, edge otherwise
reg [8:0] lift; reg [5:0] layer;
reg [7:0] min1, min2, q; reg [4:0] min_index;
reg parity, syndrome_fail;
wire idle = (state == E_IDLE);

// ---------------- host byte protocol ----------------
localparam CMD=4'd0, WA=4'd1, WS=4'd2, W0=4'd3, W1=4'd4, W2=4'd5, W3=4'd6, WRITE=4'd7,
           RA=4'd8, READ=4'd9, SDATA=4'd10, SEND=4'd11, POP=4'd12, TX=4'd13;
reg [3:0] hstate;
reg [15:0] buffer;        // write data, read data and stream byte share this
reg [2:0] regsel; reg reg_ok; reg [1:0] strobe; reg rx_last;
reg bad, flag_last, flag_valid, header_pending; reg [2:0] remaining;

assign host_rx_ready = (hstate <= W3) || (hstate == RA) || (hstate == SDATA);
assign host_tx_valid = (hstate == TX);
assign host_tx_data = header_pending ? {{6{bad}}, flag_last, flag_valid} : buffer[7:0];

wire cfg_valid; wire [2:0] i_ls;
lifting_size_decoder U_LS (.zc(zc), .i_ls(i_ls), .valid(cfg_valid));

wire commit = (hstate == WRITE) && reg_ok && idle;
wire start = commit && regsel == 3'd0 && strobe[0] && buffer[0] && cfg_valid;
wire stream_valid = (hstate == SEND);
wire stream_ready;
wire out_valid = (state == O_SEND);
wire out_pop = out_valid && (hstate == POP);
wire out_last; wire out_bit;

always @(posedge clk or negedge rst_n)
    if (!rst_n) hstate <= CMD;
    else case (hstate)
        CMD: if (host_rx_valid) case (host_rx_data)
                8'h01: hstate <= WA;
                8'h02: hstate <= RA;
                8'h03, 8'h04: hstate <= SDATA;
                8'h05: hstate <= POP;
                default: hstate <= TX;
             endcase
        WA, WS, W0, W1, W2, W3: if (host_rx_valid) hstate <= hstate + 4'd1;
        RA: if (host_rx_valid) hstate <= READ;
        SDATA: if (host_rx_valid) hstate <= SEND;
        SEND: if (stream_ready) hstate <= TX;
        WRITE, READ, POP: hstate <= TX;
        TX: if (host_tx_ready && remaining == 3'd1) hstate <= CMD;
        default: hstate <= CMD;
    endcase

reg [15:0] read_data;
always @* begin
    read_data = 16'd0;
    if (reg_ok) case (regsel)
        3'd1: read_data = {11'd0, limit, error, success, done, !idle};
        3'd2: read_data = {15'd0, bg};
        3'd3: read_data = {6'd0, zc};
        3'd4: read_data = {8'd0, max_iter};
        3'd5: read_data = {1'b0, loaded_count};
        3'd6: read_data = {8'd0, iteration};
        3'd7: read_data = {1'b0, output_count};
        default: read_data = 16'd0;
    endcase
end

always @(posedge clk) begin
    if (hstate == CMD) begin
        rx_last <= host_rx_data[2];
        bad <= 1'b1; flag_last <= 1'b1; flag_valid <= 1'b1;   // 0xFF unless replaced
        remaining <= 3'd1; header_pending <= 1'b1;
    end
    if (hstate == WA || hstate == RA) begin
        regsel <= host_rx_data[4:2];
        reg_ok <= (host_rx_data[7:5] == 3'd0) && (host_rx_data[1:0] == 2'd0);
    end
    if (hstate == WS) strobe <= host_rx_data[1:0];
    if (hstate == WRITE || hstate == READ || hstate == SEND) begin
        bad <= 1'b0; flag_last <= 1'b0; flag_valid <= 1'b0;
    end
    if (hstate == POP) begin
        bad <= 1'b0; flag_last <= out_valid && out_last; flag_valid <= out_valid;
        remaining <= 3'd2;
    end
    if (hstate == READ) remaining <= 3'd5;
    if (hstate == TX && host_tx_ready) begin
        header_pending <= 1'b0;
        remaining <= remaining - 3'd1;
    end
    if (hstate == W0 || hstate == SDATA) buffer[7:0] <= host_rx_data;
    if (hstate == W1) buffer[15:8] <= host_rx_data;
    if (hstate == READ) buffer <= read_data;
    if (hstate == POP) buffer <= {15'd0, out_valid && out_bit};
    if (hstate == TX && host_tx_ready && !header_pending) buffer <= {8'd0, buffer[15:8]};
end

always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
        bg <= 1'b0; zc <= 10'd2; max_iter <= 8'd10;
    end else if (commit) begin
        if (regsel == 3'd2 && strobe[0]) bg <= buffer[0];
        if (regsel == 3'd3 && strobe[0]) zc[7:0] <= buffer[7:0];
        if (regsel == 3'd3 && strobe[1]) zc[9:8] <= buffer[9:8];
        if (regsel == 3'd4 && strobe[0]) max_iter <= buffer[7:0];
    end

// ---------------- shared sequencing ----------------
wire range_ok; wire [9:0] range_first, range_last;
shared_row_range_decoder U_RANGE (.bg_select(bg), .layer_index(layer),
    .range_valid(range_ok), .range_first(range_first), .range_last(range_last));

wire by_column = (state == E_LOAD) || (state == O_READ) || (state == O_SEND);
wire [9:0] idx_end = by_column ? (bg ? 10'd51 : 10'd67) :
                     (state == E_CLEAR) ? (bg ? 10'd512 : 10'd315) : range_last;
wire idx_last = (idx == idx_end);
wire [9:0] lift_inc = {1'b0, lift} + 10'd1;
wire lift_last = (lift_inc == zc);
wire layer_last = (layer == (bg ? 6'd41 : 6'd45));
wire [9:0] edge_base = bg ? 10'd316 : 10'd0;
wire block_last = idx_last && lift_last;
assign out_last = block_last;

// ---------------- edge metadata ----------------
wire layer_state = (state == L_READ) || (state == L_RELOAD) || (state == L_WRITE);
wire edge_state = layer_state || (state == S_READ);
wire [8:0] coef_index, coef_shift, shift; wire coef_needed, coef_ready, fault;
wire [6:0] col;
wire invalidate;
v17_column_rom U_COLUMN_ROM (.req_valid(edge_state), .bg(bg), .row(layer), .last(idx_last),
    .logical_addr(idx), .i_ls(i_ls), .zc(zc), .external_metadata(coef_shift),
    .coefficient_index(coef_index), .coefficient_needed(coef_needed),
    .valid(), .edge_addr(), .col(col), .shift(shift));
wire md_req_valid, md_req_ready, md_resp_valid; wire [17:0] md_req_addr; wire [7:0] md_resp_rdata;
v17_coefficient_unit U_COEFFICIENT (.clk(clk), .rst_n(rst_n), .invalidate(invalidate),
    .lookup(coef_needed), .index(coef_index), .i_ls(i_ls), .zc(zc),
    .ready(coef_ready), .shift(coef_shift), .fault(fault),
    .req_valid(md_req_valid), .req_ready(md_req_ready), .req_addr(md_req_addr),
    .resp_valid(md_resp_valid), .resp_rdata(md_resp_rdata));
wire edge_go = edge_state && (!coef_needed || coef_ready);

// ---------------- shared address generator ----------------
// 384*n = (3*n) << 7
wire [11:0] idx3 = {2'b00, idx} + {1'b0, idx, 1'b0};
wire [17:0] block_addr = {idx3[10:0], 7'd0} + {9'd0, lift};
wire [9:0] rotated = {1'b0, lift} + {1'b0, shift};
wire [10:0] rotated_sub = {1'b0, rotated} - {1'b0, zc};
wire [8:0] wrapped = rotated_sub[10] ? rotated[8:0] : rotated_sub[8:0];
wire [8:0] col3 = {2'b00, col} + {1'b0, col, 1'b0};
wire [14:0] column_addr = {col3[7:0], 7'd0} + {6'd0, wrapped};

// ---------------- memory ----------------
wire step; wire [7:0] llr_dout, edge_dout;
wire writing = (state == L_WRITE);
wire [7:0] alu, r_new;
ldpc_external_memory_adapter U_ADAPTER (.clk(clk), .rst_n(rst_n),
    .metadata_req_valid(md_req_valid), .metadata_req_ready(md_req_ready),
    .metadata_req_addr(md_req_addr), .metadata_resp_valid(md_resp_valid),
    .metadata_resp_rdata(md_resp_rdata),
    .llr_en_a((state == E_LOAD && stream_valid) || edge_go || (state == O_READ)),
    .llr_we_a((state == E_LOAD) || writing),
    .llr_addr_a(by_column ? block_addr[14:0] : column_addr),
    .llr_din_a(writing ? alu : buffer[7:0]), .llr_dout_a(llr_dout),
    .edge_en_a((state == E_CLEAR) || (edge_go && layer_state)),
    .edge_we_a((state == E_CLEAR) || writing),
    .edge_addr_a(block_addr), .edge_din_a(writing ? r_new : 8'd0), .edge_dout_a(edge_dout),
    .llr_en_b(1'b0), .llr_addr_b(15'd0), .llr_dout_b(),
    .batch_busy(), .batch_done(step),
    .mem_valid(mem_valid), .mem_phase(mem_phase), .mem_tx(mem_tx),
    .mem_rx(mem_rx), .mem_ack(mem_ack));
assign out_bit = llr_dout[7];
assign stream_ready = (state == E_LOAD) && step;

// ---------------- serial check-node arithmetic (unchanged from V16) ----------------
wire [7:0] magnitude = (idx[4:0] == min_index) ? min2 : min1;
assign r_new = (parity ^ q[7]) ? ((~magnitude) + 8'd1) :
               ((magnitude == 8'd128) ? 8'd127 : magnitude);
sat_addsub U_ALU (.A(writing ? q : llr_dout), .B(writing ? r_new : edge_dout),
    .sub(!writing), .Y(alu), .overflow(), .cout());
wire [7:0] q_mag = alu[7] ? ((~alu) + 8'd1) : alu;
wire row_parity = parity ^ llr_dout[7];

// ---------------- sequencer ----------------
wire advance = step || out_pop;
wire row_end = idx_last && lift_last;            // last edge of last lift in a layer
wire iterate = (state == S_READ) && row_end && layer_last &&
               (syndrome_fail || row_parity) && (iteration < max_iter);
wire syndrome_end = (state == S_READ) && step && row_end && layer_last && !iterate;
wire load_error = (state == E_LOAD) && step && (rx_last != block_last);

reg [9:0] idx_next; reg [8:0] lift_next; reg [5:0] layer_next; reg [3:0] state_next;
always @* begin
    idx_next = idx; lift_next = lift; layer_next = layer; state_next = state;
    case (state)
        E_IDLE: if (start) begin
            idx_next = 10'd0; lift_next = 9'd0; state_next = E_LOAD;
        end
        E_LOAD, E_CLEAR, O_SEND: if (advance) begin
            lift_next = lift_last ? 9'd0 : lift_inc[8:0];
            if (lift_last) idx_next = idx + 10'd1;
            if (state == O_SEND) state_next = O_READ;
            if (load_error) state_next = E_IDLE;
            else if (block_last) begin
                idx_next = edge_base;
                layer_next = 6'd0;
                state_next = (state == E_LOAD) ? E_CLEAR :
                             (state == E_CLEAR) ? L_READ : E_IDLE;
            end
        end
        L_READ: if (step) begin
            idx_next = idx_last ? range_first : idx + 10'd1;
            if (idx_last) state_next = L_RELOAD;
        end
        L_RELOAD: if (step) state_next = L_WRITE;
        L_WRITE, S_READ: if (step) begin
            idx_next = idx + 10'd1;
            if (state == L_WRITE) state_next = idx_last ? L_READ : L_RELOAD;
            if (idx_last) begin
                lift_next = lift_last ? 9'd0 : lift_inc[8:0];
                if (!lift_last) idx_next = range_first;
                else if (!layer_last) layer_next = layer + 6'd1;
                else begin
                    layer_next = 6'd0; idx_next = edge_base;
                    if (state == L_WRITE) state_next = S_READ;
                    else if (iterate) state_next = L_READ;
                    else begin idx_next = 10'd0; state_next = O_READ; end
                end
            end
        end
        O_READ: if (step) state_next = O_SEND;
        default: state_next = E_IDLE;
    endcase
end
assign invalidate = (step && state != L_RELOAD) || idle;

always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
        state <= E_IDLE; done <= 1'b0; success <= 1'b0; limit <= 1'b0; error <= 1'b0;
        loaded_count <= 15'd0; output_count <= 15'd0; iteration <= 8'd0;
    end else begin
        state <= state_next;
        if (start) begin
            done <= 1'b0; success <= 1'b0; limit <= 1'b0; error <= 1'b0;
            loaded_count <= 15'd0;
        end
        if (stream_ready) loaded_count <= loaded_count + 15'd1;
        if (load_error || fault) begin done <= 1'b1; error <= 1'b1; end
        if (state == E_CLEAR && step && block_last) iteration <= 8'd1;
        if (iterate && step) iteration <= iteration + 8'd1;
        if (syndrome_end) begin
            done <= 1'b1;
            success <= !(syndrome_fail || row_parity);
            limit <= syndrome_fail || row_parity;
            output_count <= loaded_count;
        end
    end

wire enter_read = (state_next == L_READ) && (state != L_READ);
always @(posedge clk or negedge rst_n)
    if (!rst_n) begin idx <= 10'd0; lift <= 9'd0; layer <= 6'd0; end
    else begin idx <= idx_next; lift <= lift_next; layer <= layer_next; end
always @(posedge clk) begin
    if (enter_read) begin
        min1 <= 8'hFF; min2 <= 8'hFF;
    end else if (state == L_READ && step) begin
        if (q_mag < min1) begin min2 <= min1; min1 <= q_mag; min_index <= idx[4:0]; end
        else if (q_mag < min2) min2 <= q_mag;
    end
    if (enter_read || (state == L_WRITE && state_next == S_READ)) parity <= 1'b0;
    else if (state == L_READ && step) parity <= parity ^ alu[7];
    else if (state == S_READ && step) parity <= !idx_last && row_parity;
    if (state == L_WRITE) syndrome_fail <= 1'b0;
    else if (state == S_READ && step && idx_last && row_parity) syndrome_fail <= 1'b1;
    if (state == L_RELOAD && step) q <= alu;
end

`ifndef SYNTHESIS
// Reference checks: V16 shadow graph ROM, V16 address generator, parallel datapath.
wire rv; wire [5:0] rrow; wire [6:0] rcol; wire [8:0] rshift;
bg_rom R_ROM (.bg_select(bg), .edge_addr(idx), .i_ls(i_ls), .zc(zc), .edge_valid(rv),
    .row_index(rrow), .col_index(rcol), .shift_value(rshift));
wire [14:0] rla; wire [17:0] rea; wire rav, rae;
ldpc_edge_address_generator R_AG (.bg_select(bg), .row_index(layer), .col_index(rcol),
    .shift_value(rshift), .current_edge_addr(idx), .zc(zc), .lifted_index(lift),
    .llr_addr(rla), .edge_addr(rea), .source_index(), .address_valid(rav), .address_error(rae));
reg [151:0] ref_L, ref_R; wire [151:0] ref_Q, ref_Rn, ref_Ln; wire [7:0] rm1, rm2;
wire [4:0] pos = idx - range_first;
generalized_cnu_vnu_layer R_CNU (.degree(range_last[4:0] - range_first[4:0] + 5'd1),
    .L_values(ref_L), .R_old_values(ref_R), .Q_values(ref_Q), .R_new_values(ref_Rn),
    .L_new_values(ref_Ln), .min1(rm1), .min2(rm2));
integer meta_checks = 0, write_checks = 0;
always @(posedge clk) if (rst_n && step) begin
    if (edge_state) begin
        if (rv !== 1'b1 || range_ok !== 1'b1 || rrow !== layer || rcol !== col ||
            rshift !== shift || rav !== 1'b1 || rla !== column_addr || rea !== block_addr)
            $fatal(1, "V17 EDGE METADATA MISMATCH layer=%0d edge=%0d lift=%0d", layer, idx, lift);
        meta_checks = meta_checks + 1;
    end
    if (state == L_READ) begin ref_L[pos*8 +: 8] <= llr_dout; ref_R[pos*8 +: 8] <= edge_dout; end
    if (writing) begin
        if (q !== ref_Q[pos*8 +: 8] || r_new !== ref_Rn[pos*8 +: 8] ||
            alu !== ref_Ln[pos*8 +: 8] || min1 !== rm1 || min2 !== rm2)
            $fatal(1, "V17 DATAPATH MISMATCH layer=%0d edge=%0d lift=%0d", layer, idx, lift);
        write_checks = write_checks + 1;
    end
end
final $display("V17 REFERENCE CHECKS: metadata=%0d writes=%0d", meta_checks, write_checks);
`endif
endmodule
