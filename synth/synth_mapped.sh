#!/bin/bash
# Map the core to a standard-cell library that you are licensed to use.
#   LIBERTY=/path/to/cells.lib OUT=mapped.v synth/synth_mapped.sh
# No library is included. The tapeout used the foundry's library with some cells excluded,
# so results with another library or cell list will differ.
set -e
: "${LIBERTY:?set LIBERTY to a Liberty file}"; OUT=${OUT:-mapped.v}
cd "$(dirname "$0")/.."
yosys -p "read_verilog -sv -DSYNTHESIS $(echo rtl/*.v)
hierarchy -check -top ldpc_v16_packet_top
synth -top ldpc_v16_packet_top -noabc; flatten; opt -full; clean
read_liberty -lib \"$LIBERTY\"
dfflibmap -liberty \"$LIBERTY\"
abc -liberty \"$LIBERTY\"
clean; check; stat -liberty \"$LIBERTY\"
write_verilog -noattr \"$OUT\""
