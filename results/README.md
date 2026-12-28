# Results

These tables were extracted from the verification logs of the final design on 28 December 2026. The logs are not included because some contain foundry cell names and local paths.

| File | Contents |
|---|---|
| `regression_123.csv` | 123 cases on RTL and on the final gates |
| `stress_final_gates_42.csv` | 42 stress runs on the final gates |
| `postlayout_sdf_6.csv` | Simulation with cell and wire delays, 3 corners |
| `noisy_channel_gates_152.csv` | Noisy blocks on the E13 gates, compared with the software model |
| `frame_errors_model.csv` | Blocks not corrected against noise, software model only |

`llr_scale` is the factor applied to the channel LLRs before rounding to 8 bits.
