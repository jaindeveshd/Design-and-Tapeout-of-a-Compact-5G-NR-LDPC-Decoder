`timescale 1ns/1ps

module tb_v16_sweep;

    reg aclk;
    reg aresetn;

    // AXI4-Stream input
    reg [7:0] s_axis_tdata;
    reg s_axis_tvalid;
    wire s_axis_tready;
    reg s_axis_tlast;

    // AXI4-Stream output
    wire [7:0] m_axis_tdata;
    wire m_axis_tvalid;
    reg m_axis_tready;
    wire m_axis_tlast;

    // AXI4-Lite write address
    reg [7:0] s_axi_awaddr;
    reg s_axi_awvalid;
    wire s_axi_awready;

    // AXI4-Lite write data
    reg [31:0] s_axi_wdata;
    reg [3:0] s_axi_wstrb;
    reg s_axi_wvalid;
    wire s_axi_wready;

    // AXI4-Lite write response
    wire [1:0] s_axi_bresp;
    wire s_axi_bvalid;
    reg s_axi_bready;

    // AXI4-Lite read address
    reg [7:0] s_axi_araddr;
    reg s_axi_arvalid;
    wire s_axi_arready;

    // AXI4-Lite read data
    wire [31:0] s_axi_rdata;
    wire [1:0] s_axi_rresp;
    wire s_axi_rvalid;
    reg s_axi_rready;

    integer i;
    integer output_beats;
    integer error_count;
    integer timeout_count;
    reg [31:0] status_value;
reg [7:0] llr_vector [0:26111];
reg expected_bits [0:26111];
    // AXI output backpressure stability checker
    reg stall_previous;
    reg [7:0] stalled_data;
    reg stalled_last;
    integer backpressure_checks;

    // ------------------------------------------------
    // DUT
    // ------------------------------------------------

    wire clk = aclk;
    wire rst_n = aresetn;

    wire mem_valid;
    wire [1:0] mem_phase;
    wire [7:0] mem_tx;
    wire [7:0] mem_rx;
    wire mem_ack;


    reg [7:0] host_rx_data = 0;
    reg host_rx_valid = 0;
    wire host_rx_ready;

    wire [7:0] host_tx_data;
    wire host_tx_valid;
    reg host_tx_ready = 0;

    reg [7:0] output_flags, output_data;

    ldpc_v16_pad_top dut (
        .aclk(aclk),
        .aresetn(aresetn),

        .host_rx_data(host_rx_data),
        .host_rx_valid(host_rx_valid),
        .host_rx_ready(host_rx_ready),

        .host_tx_data(host_tx_data),
        .host_tx_valid(host_tx_valid),
        .host_tx_ready(host_tx_ready),

        .mem_valid(mem_valid),
        .mem_phase(mem_phase),
        .mem_tx(mem_tx),
        .mem_rx(mem_rx),
        .mem_ack(mem_ack)
    );


    // ------------------------------------------------
    // GTKWave waveform recording
    

    // Clock
    // ------------------------------------------------

    initial begin
        aclk = 1'b0;
        forever #50 aclk = ~aclk;
    end

    // ------------------------------------------------
    // AXI4-Lite write task
    // AW and W are deliberately sent independently.
    // ------------------------------------------------


    task host_send;
        input [7:0] data;
        begin
            @(negedge aclk);
            host_rx_data = data;
            host_rx_valid = 1;

            @(posedge aclk);
            while (host_rx_ready !== 1'b1)
                @(posedge aclk);

            @(negedge aclk);
            host_rx_valid = 0;
        end
    endtask

    task host_receive;
        output [7:0] data;
        begin
            @(posedge aclk);

            while (host_tx_valid !== 1'b1)
                @(posedge aclk);

            data = host_tx_data;

            repeat (3) begin
                @(posedge aclk);

                if (host_tx_valid !== 1'b1 ||
                    host_tx_data !== data)
                    $fatal(1,"Host backpressure violation");

                backpressure_checks = backpressure_checks + 1;
            end

            @(negedge aclk);
            host_tx_ready = 1;

            @(posedge aclk);

            @(negedge aclk);
            host_tx_ready = 0;
        end
    endtask

    task axi_write;
        input [7:0] address;
        input [31:0] data;
        reg [7:0] result;
        begin
            host_send(8'h01);
            host_send(address);
            host_send(8'h0F);

            host_send(data[7:0]);
            host_send(data[15:8]);
            host_send(data[23:16]);
            host_send(data[31:24]);

            host_receive(result);

            if (result !== 8'h00)
                $fatal(1,"Host register write failed");
        end
    endtask

    task axi_read;
        input [7:0] address;
        output [31:0] data;

        reg [7:0] result;

        begin
            host_send(8'h02);
            host_send(address);

            host_receive(result);

            if (result !== 8'h00)
                $fatal(1,"Host register read failed");

            host_receive(data[7:0]);
            host_receive(data[15:8]);
            host_receive(data[23:16]);
            host_receive(data[31:24]);
        end
    endtask

    task send_input_beat;
        input [7:0] data;
        input last;

        reg [7:0] result;

        begin
            host_send(last ? 8'h04 : 8'h03);
            host_send(data);

            host_receive(result);

            if (result !== 8'h00)
                $fatal(1,"Host LLR input failed");
        end
    endtask


    // ------------------------------------------------
    
    string base_path;

    integer bg;
    integer zc;
    integer max_iter;
    integer expected_success;
    integer expected_iter;
    integer n;
    integer polls;
    integer tick;

    initial begin

        if (!$value$plusargs("CASE=%s",base_path) ||
            !$value$plusargs("BG=%d",bg) ||
            !$value$plusargs("ZC=%d",zc) ||
            !$value$plusargs("LIMIT=%d",max_iter) ||
            !$value$plusargs("SUCCESS=%d",expected_success) ||
            !$value$plusargs("ITER=%d",expected_iter) ||
            !$value$plusargs("N=%d",n))
            $fatal(1,"Missing regression arguments");

        if (n <= 0 || n > 26112)
            $fatal(1,"Invalid vector length");

        $readmemh(
            $sformatf("%s.llr",base_path),
            llr_vector,0,n-1
        );

        $readmemh(
            $sformatf("%s.expected",base_path),
            expected_bits,0,n-1
        );

        aresetn = 0;

        s_axis_tdata = 0;
        s_axis_tvalid = 0;
        s_axis_tlast = 0;

        m_axis_tready = 0;

        s_axi_awaddr = 0;
        s_axi_awvalid = 0;
        s_axi_wdata = 0;
        s_axi_wstrb = 0;
        s_axi_wvalid = 0;
        s_axi_bready = 0;
        s_axi_araddr = 0;
        s_axi_arvalid = 0;
        s_axi_rready = 0;

        output_beats = 0;
        error_count = 0;
        backpressure_checks = 0;
        stall_previous = 0;

        repeat (5) @(posedge aclk);
        @(negedge aclk);
        aresetn = 1;
        repeat (5) @(posedge aclk);

        $display("======================================");
        $display("BG=%0d Zc=%0d LIMIT=%0d N=%0d",
                 bg,zc,max_iter,n);
        $display("======================================");

        // Configure decoder.

        axi_write(8'h08,bg-1);
        axi_write(8'h0C,zc);
        axi_write(8'h10,max_iter);

        axi_read(8'h08,status_value);

        if (status_value !== (bg-1))
            $fatal(1,"BG configuration mismatch");

        axi_read(8'h0C,status_value);

        if (status_value !== zc)
            $fatal(1,"Zc configuration mismatch");

        axi_read(8'h10,status_value);

        if (status_value !== max_iter)
            $fatal(1,"Iteration configuration mismatch");

        axi_write(8'h00,1);

        // Send LLRs with intermittent input gaps.

        for (i=0;i<n;i=i+1) begin

            if (i%5 == 0)
                repeat (2) @(negedge aclk);

            send_input_beat(
                llr_vector[i],
                i == n-1
            );

        end

        // Wait for decoder completion.

        polls = 0;
        status_value = 0;

        while (status_value[1] !== 1'b1 &&
               polls < 100000000) begin

            axi_read(8'h04,status_value);

            polls = polls + 1;

        end

        if (status_value[1] !== 1'b1)
            $fatal(1,"Decoder completion timeout");

        if (status_value[3] !== 1'b0)
            $fatal(1,"Unexpected decoder error");

        if (status_value[2] !== (expected_success != 0))
            $fatal(1,
                   "Syndrome mismatch: expected=%0d got=%0d",
                   expected_success,status_value[2]);

        if (status_value[4] !== (expected_success == 0))
            $fatal(1,"Iteration-limit status mismatch");

        $display("STATUS = %08h",status_value);

        // Check iteration count.

        axi_read(8'h18,status_value);

        if (status_value !== expected_iter)
            $fatal(1,
                   "Iteration mismatch: expected=%0d got=%0d",
                   expected_iter,status_value);

        $display("Iteration count: %0d",status_value);

        axi_read(8'h14,status_value);

        if (status_value !== n)
            $fatal(1,"Loaded LLR count mismatch");


        // Retrieve every result through the host protocol.
        output_beats = 0;
        tick = 0;

        while (output_beats < n && tick < 80*n+1000) begin

            host_send(8'h05);
            host_receive(output_flags);
            host_receive(output_data);

            if (output_flags[7:2] !== 6'd0)
                $fatal(1,"Invalid output flags");

            if (output_flags[0] === 1'b1) begin

                if (output_data !==
                    {7'd0,expected_bits[output_beats]})
                    $fatal(1,"BIT MISMATCH index=%0d",
                           output_beats);

                if (output_flags[1] !==
                    (output_beats == n-1))
                    $fatal(1,"Host TLAST mismatch");

                output_beats = output_beats + 1;

            end else begin

                if (output_flags !== 8'd0 ||
                    output_data !== 8'd0)
                    $fatal(1,"Invalid empty response");
            end

            tick = tick + 1;
        end

        if (output_beats != n)
            $fatal(1,"Incomplete host output");

        axi_read(8'h1C,status_value);

        if (status_value !== n)
            $fatal(1,"Output count register mismatch");


        repeat (10) begin
            host_send(8'h05);
            host_receive(output_flags);
            host_receive(output_data);

            if (output_flags !== 8'd0 ||
                output_data !== 8'd0)
                $fatal(1,"Unexpected extra output");
        end

        $display("Output bits checked: %0d",output_beats);
        $display("Backpressure checks: %0d",backpressure_checks);
        $display("Output errors: 0");

        if (transactions !=
            (2*n + ((bg == 1) ? 316 : 197)
            * zc * (1 + 7*expected_iter)))
            $fatal(1,
                "FULL DECODER TRANSACTION COUNT MISMATCH");

        if (stalled_cycles == 0)
            $fatal(1, "MEMORY STALLS NOT EXERCISED");

        $display("Memory transactions: %0d",
                 transactions);

        $display("Memory ACK stall cycles: %0d",
                 stalled_cycles);

        $display("Decoder test cycles: %0d", cycles);

        $display("PASS: V16 EXTERNAL MEMORY TRANSACTIONS");

        $display("PASS: END-TO-END BG=%0d ZC=%0d",
                 bg,zc);

        $finish;

    end

    initial begin

        wait (n > 0 && zc > 0 && bg > 0);

        #(64'd10000000 + 64'd3000 *
            (2*n + ((bg == 1) ? 316 : 197)
            * zc * (1 + 7*max_iter)));

        $fatal(1,"Regression watchdog timeout");

    end

function integer reference_ils(input integer z);
begin
case (z)
    2,4,8,16,32,64,128,256: reference_ils = 0;
    3,6,12,24,48,96,192,384: reference_ils = 1;
    5,10,20,40,80,160,320: reference_ils = 2;
    7,14,28,56,112,224: reference_ils = 3;
    9,18,36,72,144,288: reference_ils = 4;
    11,22,44,88,176,352: reference_ils = 5;
    13,26,52,104,208: reference_ils = 6;
    15,30,60,120,240: reference_ils = 7;
    default: reference_ils = -1;
endcase
end
endfunction

// Off-chip memory model
    reg [7:0] llr_memory [0:26111];
    reg [7:0] edge_memory [0:196991];

    reg [7:0] coefficient_memory [0:8191];
    integer coefficient_reads = 0;
    reg [17:0] previous_coefficient_address;
    string coefficient_path;

    initial begin
        if (!$value$plusargs("COEFF=%s", coefficient_path))
            $fatal(1, "Missing coefficient image");

        $readmemh(coefficient_path, coefficient_memory);
    end

    reg model_write;
    reg model_region;
    reg [17:0] model_addr;

    integer cycles = 0;
    integer transactions = 0;
    integer batches = 0;
    integer stalled_cycles = 0;

    // Introduce deterministic acknowledgement delays.
    assign mem_ack =
        rst_n && mem_valid && ((cycles % 3) != 0);

    assign mem_rx =
        (mem_valid && mem_phase == 2'd3 &&
         !model_write) ?
        (model_region ?
            ((model_addr >= 204800) ?
                coefficient_memory[model_addr-204800] :
                edge_memory[model_addr]) :
            llr_memory[model_addr]) : 8'd0;

    always @(posedge clk) begin
        if (!rst_n) begin
            cycles <= 0;
            model_write <= 0;
            model_region <= 0;
            model_addr <= 0;
            transactions <= 0;
            coefficient_reads <= 0;
            previous_coefficient_address <= 0;
            stalled_cycles <= 0;
        end else begin

            cycles <= cycles + 1;

            if (mem_valid && !mem_ack)
                stalled_cycles <= stalled_cycles + 1;

            if (mem_valid && mem_ack) begin
                case (mem_phase)

                    2'd0: begin
                        model_write <= mem_tx[7];
                        model_region <= mem_tx[6];
                        model_addr[17:16] <= mem_tx[1:0];
                    end

                    2'd1:
                        model_addr[15:8] <= mem_tx;

                    2'd2:
                        model_addr[7:0] <= mem_tx;

                    2'd3: begin

                        if ((!model_region &&
                             model_addr >= 26112) ||
                            (model_region &&
                             model_addr >= 196992 &&
                             !(model_addr >= 204800 &&
                               model_addr <= 212991)))
                            $fatal(1, "ADDRESS OUT OF RANGE");

                        if (!model_write &&
                            (^mem_rx === 1'bx))
                            $fatal(1,
                                "UNINITIALIZED MEMORY READ");

                        if (model_region && model_addr >= 204800) begin

                            if (model_write)
                                $fatal(1, "COEFFICIENT MEMORY WRITE");

                            if (coefficient_reads % 2 == 0) begin
                                if (model_addr[0] != 0)
                                    $fatal(1, "EXPECTED LOW BYTE");
                            end else begin
                                if (model_addr !=
                                    previous_coefficient_address + 1)
                                    $fatal(1, "COEFFICIENT BYTE ORDER");
                            end

                            previous_coefficient_address <= model_addr;
                            coefficient_reads <= coefficient_reads + 1;

                        end else if (model_write) begin
                            if (model_region)
                                edge_memory[model_addr]
                                    <= mem_tx;
                            else
                                llr_memory[model_addr]
                                    <= mem_tx;
                        end

                        if (!(model_region && model_addr >= 204800))
                            transactions <= transactions + 1;
                    end

                endcase
            end
        end
    end

    


integer e55_coeff_reads = 0;

always @(posedge clk) begin

    if (rst_n !== 1'b1)
        e55_coeff_reads <= 0;

    else if (
        mem_valid === 1'b1 &&
        mem_ack === 1'b1 &&
        mem_phase === 2'd3 &&
        model_write === 1'b0 &&
        model_addr >= 18'd204800 &&
        model_addr <= 18'd212991
    )
        e55_coeff_reads <= e55_coeff_reads + 1;

end

final begin
    $display("E55 COEFFICIENT BYTE READS: %0d",
             e55_coeff_reads);
end


endmodule
