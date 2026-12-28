# Design and Tapeout of a Compact 5G NR LDPC Decoder

A serial 5G NR LDPC decoder taken from Verilog to a GDSII layout prepared for tapeout in SCL's 1.2 µm C1D process (two metal layers), using open-source EDA tools. It supports both 5G base graphs and all 51 lifting sizes (Zc = 2 to 384).

**Status, 28 December 2026.** The layout (V17) passes every check in the project's plan. It has **not** been fabricated, measured, or approved by the foundry, and nobody outside the project has reviewed the results. Open risks are in [docs/signoff.md](docs/signoff.md).

**What is in this repository.** The RTL, testbenches, test vectors, result tables and documentation. The layout, netlists and foundry files are left out because the process design kit is under a non-disclosure agreement. See [docs/confidentiality.md](docs/confidentiality.md).

## Highlights

- **Full 5G NR code coverage in one small core.** Both base graphs and all 51 lifting sizes, selected at run time through registers.
- **Complete RTL-to-GDSII flow with open-source EDA tools:** Verilator, Icarus Verilog, Yosys, OpenROAD, ngspice and KLayout.
- **Logic area cut from 43.8 to 4.4 mm² before layout.** Serial processing, shared hardware and external memory made a design that was more than twice too big fit the die.
- **Routed cleanly on only two metal layers.** Rewriting the control logic halved the cell area from V16 to V17 and removed 60 % of the flip-flops.
- **Clean physical checks:** 0 DRC results, matching LVS, and no setup or hold violations in three corners.
- **Tested in depth:** 123 regression cases on both RTL and final gates, plus 42 stress runs with over 390 million checks, 681 frames and 1,551 resets.
- **Corrects real noise.** At the recommended input scale, all 50 noisy blocks tested at 3 and 4 dB were fully corrected, and the gates matched a bit-exact model on all 152 noisy blocks.
- **Reproducible.** The full RTL regression runs from this repository in minutes, with no PDK.

## Results

| Item | Value |
|---|---|
| Function | BG1 and BG2, all 51 lifting sizes, 8-bit LLRs, layered min-sum, stops early when all parity checks pass |
| Die | 5.0 × 5.0 mm, 52 pads (42 signal, 2 unused, 8 supply) |
| Logic in the final layout | 6,489 standard cells, 250 of them flip-flops; about 6.9 mm² of cell area |
| Clock | 3 MHz |
| Setup / hold slack, worst corner | +191.67 ns / +1.69 ns |
| Estimated power | 65 mW at 5.5 V, assuming a switching activity of 0.2 |
| Foundry DRC deck | 0 results |
| Foundry LVS deck | Netlists match |
| Regression, RTL and final gates | 123 of 123 on each |
| Stress tests on the final gates | 42 of 42 |
| Post-layout simulation with wire delays | 6 of 6 decodes, 0 bit errors |

### Speed

The design puts small area first: it processes one graph edge at a time and keeps its messages in external memory. That is what lets the whole 5G code family fit in a 1.2 µm process. It is a compact demonstrator, not a decoder for live 5G traffic rates.

| Block | Clock cycles, 1 iteration | Time at 3 MHz |
|---|---:|---:|
| BG1, Zc = 2 | 89,685 | 30 ms |
| BG2, Zc = 2 | 54,982 | 18 ms |
| BG1, Zc = 384 | 17,137,886 | 5.7 s |
| BG2, Zc = 384 | 10,474,115 | 3.5 s |

These are whole test runs: loading, decoding and reading back, with a memory that stalls one cycle in three. The byte-wide memory and host links account for much of the time.

## How the area came down

| Version | Main change | Logic area |
|---|---|---:|
| V0 | Original parallel decoder | 43.84 mm² |
| V7 | One shared, compressed graph table | 33.88 mm² |
| V9 | Serial processing: 38 saturating adders became 1 | 16.86 mm² |
| V11 | Graph data re-read and values recomputed instead of stored | 13.52 mm² |
| V15 | Shared address logic, smaller graph table | 10.98 mm² |
| V17 | Control rewritten; messages and shift coefficients in external memory | 4.42 mm² |

These are pre-layout cell areas without message memory. Details and the like-for-like V16 to V17 comparison are in [docs/architecture_evolution.md](docs/architecture_evolution.md).

## Run it

You need [Verilator](https://verilator.org) 5 and Python 3. No PDK is needed.

```bash
sim/run_regression.py build
sim/run_regression.py run                  # all 123 cases
sim/run_regression.py run --shard 1/3      # or split them across terminals
sim/run_regression.py run --match bg2_ils0_zc2

sim/run_stress.sh build
sim/run_stress.sh run 1 1                  # test group 1, seed 1

yosys -s synth/synth_generic.ys            # technology-independent synthesis
```

The full regression takes a few minutes. It compares every graph lookup, address and message update with an independent reference model. Verilator 5.050 and Yosys 0.9 were used here.

## Layout of the repository

| Folder | Contents |
|---|---|
| [rtl/](rtl) | Decoder core, byte-identical to the RTL used for the tapeout |
| [sim/](sim) | Testbenches, reference models, test vectors and run scripts |
| [synth/](synth) | Generic synthesis, and a script for a library you supply |
| [results/](results) | Result tables extracted from the verification logs |
| [docs/](docs) | Architecture, protocol, design flow, verification, signoff |

## Documentation

1. [Architecture](docs/architecture.md)
2. [Host and memory protocol](docs/protocol.md)
3. [Architecture evolution, V0 to V17](docs/architecture_evolution.md)
4. [RTL-to-GDSII flow](docs/rtl_to_gdsii.md)
5. [Verification](docs/verification.md)
6. [Signoff: DRC, LVS, timing and open risks](docs/signoff.md)
7. [What is withheld, and why](docs/confidentiality.md)

## About the module name

The core module is still called `ldpc_v16_packet_top`, because V17 kept V16's pinout and test setup. The design files are in `rtl/ldpc_v17_core.v` and the modules around it.

## Author and licence

Devesh Doshi, University of Delhi.

No licence has been chosen yet, so default copyright applies. The base graph structure and shift coefficients come from the 3GPP TS 38.212 standard.
