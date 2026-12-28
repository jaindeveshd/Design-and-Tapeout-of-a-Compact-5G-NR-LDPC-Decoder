# Verification

| Test | Design under test | Result | Table |
|---|---|---|---|
| Regression | RTL | 123 of 123 | [regression_123.csv](../results/regression_123.csv) |
| Regression | Final gates with pads | 123 of 123, same cycle counts as RTL | [regression_123.csv](../results/regression_123.csv) |
| Stress | Final gates with pads | 42 of 42; 681 frames, 1,551 resets | [stress_final_gates_42.csv](../results/stress_final_gates_42.csv) |
| Post-layout | Final gates with cell and wire delays | 6 of 6 decodes, 0 bit errors | [postlayout_sdf_6.csv](../results/postlayout_sdf_6.csv) |
| Noisy channel | Gates of an earlier V17 layout (E13) | 152 of 152 agree with the software model | [noisy_channel_gates_152.csv](../results/noisy_channel_gates_152.csv) |
| Equivalence | Final netlist against mapped netlist | Equivalent; 250 of 250 flip-flops matched | |
| Reset | V17 core | Proven from any starting state | |

The RTL regression can be repeated from this repository. The gate-level runs need the foundry's library.

## Regression

- 102 cases cover each of the 51 lifting sizes on both base graphs.
- 21 reference cases cover flipped bits, several iterations and the iteration limit.
- Each case checks every decoded bit, the iteration count, the status flags and the exact number of memory accesses. The memory stalls one cycle in three.
- In RTL runs, a reference model also checks every graph lookup, address and message update as it happens.

## Stress tests

| Group | What it does |
|---:|---|
| 1 | Random register writes, byte enables and bad addresses |
| 2 | Unknown commands; start without the start bit or byte enable |
| 3 | All 1,024 values of Zc: only the 51 legal ones may start |
| 4 | Many frames back to back, with random settings and slow memory |
| 5 | Reset at random moments, then a full decode |
| 6 | Packets that are too short or too long |
| 7 | Corrupted shift coefficients |
| 8 | An LLR sent while the chip is idle |
| 9 | Long memory stalls and a stopped clock |
| 10 | Iteration limit of 255 |

Registers and memories start with random values. The gate runs cover three seeds of each group, and nine of groups 4 and 5.

The RTL has not completed the full 42-run set: one long run (group 4, seed 8) was cut off when the machine froze. The same test passes on the final gates.

## Noisy channel

Random messages were encoded with an independent 5G encoder ([py3gpp](https://github.com/catkira/py3gpp)), sent through a simulated noisy channel, and decoded by both the gates and a bit-exact software model. They agreed on all 152 blocks. In no case did the chip report success with wrong bits.

The scale of the LLRs matters because the numbers are only 8 bits wide:

- At the recommended scale of 2, all 50 blocks tested at an Eb/N0 of 3 or 4 dB were corrected.
- At a scale of 4, BG1 still fails on 1 to 3 % of blocks from 3 dB upwards. See [frame_errors_model.csv](../results/frame_errors_model.csv), from the software model with Zc = 64 and 200 blocks per point.

## Not covered

- Fabricated silicon: there is none yet.
- 3GPP conformance testing.
- Independent review.
