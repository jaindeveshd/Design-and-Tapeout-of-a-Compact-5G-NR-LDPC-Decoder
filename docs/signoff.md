# Signoff summary

Results for the final layout, 28 December 2026. The foundry's reports quote its rules and cells, so this page gives the outcome of each check instead of the report files.

Final GDS MD5: `721a6002975a4815f3749f82ddb67f86`

## DRC, LVS and equivalence

| Check | Result |
|---|---|
| Foundry DRC deck, unmodified | Ran to completion with **0 results**, in KLayout 0.30.7 and 0.30.5 |
| Foundry LVS deck, unmodified | **Netlists match**, in KLayout 0.30.7 and 0.30.5 |
| Router | 0 violations; 0 of 6,708 nets without wire |
| Logic equivalence | Equivalent; 250 of 250 flip-flops matched |
| Broken copy, to test the checks | DRC reports the added error; LVS reports a mismatch |

LVS ran on a flattened copy, because the deck does not finish on the hierarchical file. A layer-by-layer comparison found 0 differences between the two.

**Known exceptions.** The project also checked written rules that the deck does not cover. Two conditions appear only in shapes supplied by the foundry (its logo cell and its edge ring), which were not edited.

## Timing at 3 MHz

| Corner | Worst setup slack | Worst hold slack | Clock skew |
|---|---:|---:|---:|
| Slow | +191.67 ns | +3.51 ns | 0.96 ns |
| Typical | +204.50 ns | +3.16 ns | 0.78 ns |
| Fast | +244.08 ns | +1.69 ns | 0.39 ns |

- There are no setup or hold violations. Paths between flip-flops keep +1.43 ns of hold slack with a 10 % margin.
- The table assumes inputs change 20 ns after the rising clock edge.
- The timing tool **does** list slew, capacitance and fanout violations on the 21 output-pad nets. Each pad has seven drivers in parallel, and the tool checks each one as if it were alone. Transistor-level simulation shows the combined drivers meet the slew limit. No other net violates.

## Power and reliability

| Check | Result |
|---|---|
| Estimated power | 65 mW at 5.5 V, assuming an activity of 0.2 |
| Average supply drop | 8.7 mV on VDD, 10.9 mV on VSS |
| Current in supply wires | At most 30 % of the foundry's limit, for average current |
| Antenna, latch-up and ESD geometry | No problem found in the core; the foundry gives no rating for some of these |

## Open risks

1. **Little slew margin.** Wire resistance and capacitance come from the project's own extraction. If they are 10 % higher than estimated, up to 11 pins exceed the slew limit. Setup and hold still pass from half to twice the estimate.
2. **Short supply dips.** Simulated peaks reach 443 to 883 mV at 5.5 V, depending on the assumed package and on-chip capacitance. The board needs decoupling at all four supply pairs and a supply just under 5.5 V.
3. **Output pad drivers.** Seven parallel drivers per pad depart from the foundry's standard arrangement.
4. **One corner pad is mirrored** to remove a short between neighbouring pads.
5. **One of the foundry's standard supply rings is not used**, because it would short signal wires. The chip has its own ring.
6. **No foundry data** for ESD rating, latch-up current, antenna limits, or reset recovery and removal.

The foundry has not reviewed or accepted any of these.
