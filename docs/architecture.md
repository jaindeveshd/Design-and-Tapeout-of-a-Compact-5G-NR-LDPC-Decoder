# Architecture

The chip decodes one 5G NR LDPC block at a time. A host sends soft bits (LLRs) one byte at a time, the chip decodes them using an external byte-wide memory, and the host reads back the decoded bits.

```mermaid
flowchart LR
  H[Host] <-->|8-bit valid/ready| P[Host byte protocol<br/>and registers]
  P <--> S[Sequencer<br/>9 states]
  S --> G[Graph tables<br/>row ranges, columns]
  S --> A[Shared address<br/>generator]
  G --> A
  G --> C[Coefficient unit]
  S --> D[Min-sum datapath<br/>1 saturating adder/subtractor]
  A --> M[Memory adapter<br/>and link]
  C <--> M
  D <--> M
  M <-->|4-phase byte link| X[External memory<br/>LLRs, messages, coefficients]
```

## Blocks

| Block | File | Job |
|---|---|---|
| Core | `rtl/ldpc_v17_core.v` | Host protocol, registers, sequencer, address generator, min-sum datapath |
| Column table | `rtl/v17_column_rom.v` | Column of every base-graph entry; says when a shift coefficient is needed |
| Row ranges | `rtl/shared_row_range_decoder.v` | First and last entry of each base-graph row |
| Lifting sizes | `rtl/lifting_size_decoder.v` | Checks Zc against the 51 legal sizes and finds its set |
| Coefficient unit | `rtl/v17_coefficient_unit.v` | Fetches a 9-bit coefficient and reduces it modulo Zc in 8 clocks |
| Arithmetic | `rtl/sat_addsub.v` | 8-bit saturating add and subtract |
| Memory adapter | `rtl/ldpc_external_memory_adapter.v` | Orders LLR, message and coefficient accesses |
| Memory link | `rtl/external_memory_link.v` | Sends each access as four byte transfers |

## Decoding a row

For each base-graph row and each of its Zc lifted copies:

1. **Read.** For every entry, read the LLR total and the old check message, and subtract to get Q. Track the smallest and second-smallest magnitude, where the smallest was, and the sign parity.
2. **Reload and write.** For every entry, read the values again and recompute Q, then write the new message R and the new total Q + R.

Recomputing Q takes extra memory reads, but it replaces a table of up to 19 stored values with one 8-bit register.

After all rows, a separate pass checks every parity equation. Decoding stops when they all hold, or when the iteration limit is reached. The host can read which one happened.

## Arithmetic

- LLRs and messages are 8-bit two's complement. A negative total means a decoded 1.
- Totals saturate at −128 and +127. New messages are limited to −128 to +127.
- The algorithm is plain min-sum, with no normalisation factor.
- The host should send `round(2 × LLR)`, limited to ±127. Larger scales run into the 8-bit limits; see [verification](verification.md).

## Reset

Reset clears state machines, counters and host-visible registers. Data registers that are always written before use have no reset, which saves area. One clock in reset is enough to reach the reset values from any state; this was proven with a SAT solver.
