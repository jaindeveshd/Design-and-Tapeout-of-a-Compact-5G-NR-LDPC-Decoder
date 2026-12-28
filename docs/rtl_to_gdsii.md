# RTL-to-GDSII flow

| Step | Tool | What was done |
|---|---|---|
| RTL simulation | Verilator 5.050, Icarus Verilog 11 | 123 regression cases with reference models; stress tests |
| Synthesis | Yosys 0.9 with ABC | Mapping to the foundry's cells, excluding cells whose pins cannot be reached legally |
| Netlist check | ABC | Equivalence of the final netlist to the mapped one |
| Floorplan and placement | OpenROAD and project scripts | 5 × 5 mm die, 52 pads, cell rows with routing gaps |
| Clock tree | Project script | Inverter tree to 250 flip-flops; no standard clock-tree tool was used |
| Electrical repair | OpenROAD timing and project scripts | Buffers added where edges were too slow |
| Routing | OpenROAD | Two metal layers, repeated until clean |
| Timing | OpenROAD (OpenSTA) | Three corners, using wire delays from the project's own extraction |
| Post-layout simulation | Icarus Verilog | Gates with back-annotated delays in three corners |
| Driver and supply checks | ngspice, OpenROAD, project scripts | Output drivers, supply drop, current density |
| DRC and LVS | KLayout 0.30.5 and 0.30.7 | The foundry's rule decks, unmodified |

## Layout iterations

Each layout was a numbered experiment with acceptance rules written down first.

| Layout | Change | Outcome |
|---|---|---|
| E1 | Cells packed with no gaps | Rejected: routing stopped at 493 violations |
| E2 | A gap after every cell | Router clean, but 838 DRC results and 2 shorts in LVS |
| E4 | Only cells with reachable pins; stricter cell view for the router | Rejected: 2 shorts, spacing errors, slow nets |
| E8b | Gentler buffering; one corner pad mirrored | First LVS match; 13 spacing errors left |
| E10 | E8b routed a second time | No rule violations; 4 slow nets left |
| E11 | Repair buffers added in free gaps | Rejected by LVS: one net had no wire |
| E13 | That net routed; the corner pad moved to its standard position | All checks at that time passed |
| E14 | Seven parallel drivers for each output pad | DRC and LVS clean, but 10 slow nets |
| E15, E16 | Small cell swaps and repeaters | 3 nets still slightly slow in each |
| E17 | One more buffer and two swaps | **Accepted:** every planned check passed |
| Final | E17 with the foundry's edge ring, die outline and logo, and the chip number | **Final layout**; DRC and LVS repeated |

E3, E5 to E7, E9 and E12 were stopped, rejected or replaced. E18, an attempt at extra margin, was not finished and was not used.

## Lessons

- **"Router clean" is not "DRC clean".** The cell views given to the router left out some shapes, so only the foundry's own deck counts.
- **DRC alone is not enough.** It reported nothing for two overlapping pads that were shorted. LVS found the short.
- **Routers can miss errors at the edges of their work areas.** Loading the finished routing and routing again fixed them.
- **Test the checks.** Deliberately broken layouts and netlists were used to confirm that DRC, LVS and the equivalence check do fail when they should.

## Reproducing the flow

The physical scripts contain foundry names, paths and rules, so they are not included. With your own library, start from `synth/synth_mapped.sh`.
