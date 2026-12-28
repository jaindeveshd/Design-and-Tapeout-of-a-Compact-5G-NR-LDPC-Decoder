# What is withheld, and why

The foundry's rule decks state that they are provided under a non-disclosure agreement, with no redistribution or public disclosure. Its process documents are marked confidential.

| Withheld | Reason |
|---|---|
| Rule decks, cell libraries, device models, process documents | Foundry property |
| GDSII, DEF and layout images | Contain or show the foundry's cells and layers |
| Gate-level, LVS and extracted netlists | Contain cell names, pins or transistor data |
| Delay and parasitic files, detailed timing reports | Contain library timing or process values |
| DRC and LVS report files | Quote the foundry's rules and layers |
| Pad-ring RTL and physical design scripts | Use foundry cell names, sizes and paths |

What is published is the project's own work: RTL, testbenches, test vectors, scripts, result tables and descriptions. `.gitignore` blocks the usual layout, netlist and library file types.

If you hold a licence for the same process, ask the foundry which files may be shared with you.
