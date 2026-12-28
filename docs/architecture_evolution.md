# Architecture evolution, V0 to V17

The first mapping to the foundry's cells needed 43.84 mm² of logic. The core had room for about 19.3 mm² at the time, without counting any message memory. Each version up to V15 passed at least one full decode test (BG1, Zc = 2) before the next change; the broad regression started with V16.

| Version | Main change | Logic area | Change from V0 |
|---|---|---:|---:|
| V0 | Parallel decoder that handles a whole row at once | 43.84 mm² | |
| V7 | One compressed graph table shared by decoder and parity checker | 33.88 mm² | −23 % |
| V9 | Serial processing with running minimums; 38 saturating adders became 1 | 16.86 mm² | −62 % |
| V10 | Graph data re-read when needed; 304 stored bits removed | 14.56 mm² | −67 % |
| V11 | Q values recomputed during writeback; 144 more bits removed | 13.52 mm² | −69 % |
| V12 | One address generator, row-range decoder and lifting-size decoder | 12.46 mm² | −72 % |
| V14 | Shared loader counters and address arithmetic | 11.18 mm² | −74 % |
| V15 | Smaller graph table | 10.98 mm² | −75 % |
| V16 | Messages, and later shift coefficients, moved to external memory | see below | |
| V17 | Control logic rewritten | see below | |

These are pre-layout standard-cell areas without message memory.

## V16 to V17

V16 fitted by area but could not be routed on two metal layers. Three attempts ended with 361,000 to 781,000 router violations. V17 keeps V16's pins, protocol and registers, and rewrites the control:

- Host bytes go straight to the registers, with no internal 32-bit bus in between.
- One copy of the settings, edge index, lift counter and row number.
- One address generator serves loading, clearing, decoding, checking and output.
- An 8-clock subtractor replaces a full divider for reducing coefficients modulo Zc.
- Registers that are always written before use have no reset.

| Same synthesis recipe for both | V16 | V17 | Change |
|---|---:|---:|---:|
| Standard cells | 5,697 | 3,018 | −47 % |
| Flip-flops | 624 | 250 | −60 % |
| Cell area | 8.83 mm² | 4.42 mm² | −50 % |

## From synthesis to layout

| Stage | Standard cells | Cell area |
|---|---:|---:|
| V17, same recipe as V16 | 3,018 | 4.42 mm² |
| Without cells that cannot be wired legally | 3,956 | 4.80 mm² |
| Final layout, with buffers, clock tree and pad drivers | 6,489 | about 6.9 mm² |

Wiring, not cell area, was the real limit on two metal layers.

## The cost

Every step traded speed for area. V17 handles one graph edge at a time and waits for external memory on every access. See the speed table in the [README](../README.md#speed).
