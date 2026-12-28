# Host and memory protocol

All signals are synchronous to `aclk`. `aresetn` is active low.

## Ports of `ldpc_v16_packet_top`

| Port | Direction | Width | Use |
|---|---|---:|---|
| `aclk`, `aresetn` | in | 1 | Clock, reset |
| `host_rx_data`, `host_rx_valid` | in | 8, 1 | Byte from host |
| `host_rx_ready` | out | 1 | Chip accepts the byte |
| `host_tx_data`, `host_tx_valid` | out | 8, 1 | Byte to host |
| `host_tx_ready` | in | 1 | Host accepts the byte |
| `mem_valid`, `mem_phase`, `mem_tx` | out | 1, 2, 8 | Memory request |
| `mem_rx`, `mem_ack` | in | 8, 1 | Memory reply |

## Host commands

| First byte | Meaning | Following bytes | Reply |
|---|---|---|---|
| `0x01` | Write register | address, byte enables, 4 data bytes (low first) | 1 status byte |
| `0x02` | Read register | address | status byte, then 4 data bytes (low first) |
| `0x03` | Send one LLR | LLR | 1 status byte |
| `0x04` | Send the last LLR | LLR | 1 status byte |
| `0x05` | Ask for one decoded bit | none | flag byte, then data byte |

Status is `0x00` when the command is accepted. An unknown command returns `0xFF`. In the flag byte, bit 0 means a bit was available and bit 1 marks the last one.

## Registers

| Address | Name | Use |
|---|---|---|
| `0x00` | START | Write 1 to start. Ignored if Zc is not a legal lifting size |
| `0x04` | STATUS | Bit 0 busy, 1 done, 2 success, 3 error, 4 iteration limit reached |
| `0x08` | BG | 0 for BG1, 1 for BG2 |
| `0x0C` | ZC | Lifting size; 2 after reset |
| `0x10` | MAX_ITER | Iteration limit; 10 after reset |
| `0x14` | LOADED | LLRs received |
| `0x18` | ITERATIONS | Iterations used |
| `0x1C` | OUTPUT | Decoded bits available |

Settings cannot be changed while the chip is busy.

## One decode

1. Write BG, ZC and MAX_ITER, then write 1 to START.
2. Send 68 × Zc LLRs for BG1 or 52 × Zc for BG2. Use `0x04` for the last one. The first 2 × Zc are punctured in 5G; send 0 for them.
3. Read STATUS until bit 1 is set.
4. Send `0x05` repeatedly until every bit has been read.

## External memory

`mem_valid`, `mem_phase` and `mem_tx` hold still until the memory answers with `mem_ack`. Each access has four phases:

| Phase | `mem_tx` |
|---|---|
| 0 | Bit 7 write, bit 6 region, bits 1:0 address bits 17:16 |
| 1 | Address bits 15:8 |
| 2 | Address bits 7:0 |
| 3 | Write data; for a read, the memory drives `mem_rx` with `mem_ack` |

| Region | Addresses | Contents |
|---|---|---|
| 0 | 0 to 26,111 | LLR totals |
| 1 | 0 to 196,991 | Check messages |
| 1 | 204,800 to 212,991 | Shift coefficients, read-only |

Load [`sim/vectors/coefficients.hex`](../sim/vectors/coefficients.hex) into the coefficient area before the first decode.

## Rules for the board

- Change all chip inputs on the **falling** clock edge. Inputs that change exactly on the rising edge miss hold by about 2.5 ns.
- Keep `host_rx_valid` low while reset is released.
- Reset the chip after a coefficient error (it stays busy) or after sending an LLR while idle (the host port waits).
