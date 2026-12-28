// Pads replaced by wires (function only); lets the unmodified V16 testbench drive the V17 core.
module ldpc_v16_pad_top(input aclk, input [7:0] host_rx_data, input host_rx_valid, input host_tx_ready,
  input aresetn, output [7:0] host_tx_data, output host_tx_valid, output host_rx_ready,
  input [7:0] mem_rx, input mem_ack, output [7:0] mem_tx, output [1:0] mem_phase, output mem_valid);
ldpc_v16_packet_top u_packet(.aclk(aclk),.aresetn(aresetn),.host_rx_data(host_rx_data),.host_rx_valid(host_rx_valid),
 .host_rx_ready(host_rx_ready),.host_tx_data(host_tx_data),.host_tx_valid(host_tx_valid),.host_tx_ready(host_tx_ready),
 .mem_valid(mem_valid),.mem_phase(mem_phase),.mem_tx(mem_tx),.mem_rx(mem_rx),.mem_ack(mem_ack));
endmodule
