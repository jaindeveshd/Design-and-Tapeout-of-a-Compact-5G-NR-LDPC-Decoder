#!/bin/bash
# RTL stress tests: bad inputs, slow memory, resets at random moments, random power-up state.
#   run_stress.sh build
#   run_stress.sh run <group 1-10> <seed>
# Groups 4 and 10 are long (up to about 40 and 10 minutes per seed); the others take seconds to minutes.
set -e
sim=$(cd "$(dirname "$0")" && pwd); b=$sim/build; mkdir -p "$b/stress_logs"
case "$1" in
build)
  verilator --binary --timing -O3 -CFLAGS -O0 --x-initial unique --x-assign unique -Wno-fatal -Wno-lint -Wno-style \
    -DSYNTHESIS --top-module tb_corner -Mdir "$b/stress" -o stress -j 2 \
    "$sim/tb/tb_corner.sv" "$sim/tb/pad_passthrough.v" "$sim"/../rtl/*.v > "$b/stress_build.log" 2>&1 \
    && echo "build OK" || { echo "build FAILED, see $b/stress_build.log"; exit 1; } ;;
run)
  t=${2:?group}; s=${3:?seed}; log=$b/stress_logs/${t}_$s.log
  "$b/stress/stress" +T=$t +S=$s +DIR="$sim/vectors/stress" +COEFF="$sim/vectors/coefficients.hex" \
    +verilator+rand+reset+2 +verilator+seed+$((100 + s*13 + t)) > "$log" 2>&1 || true
  grep -E '^(PASS|FAIL|NOTE)' "$log" || { echo "FAIL T=$t seed=$s: no result, see $log"; exit 1; }
  grep -q '^PASS' "$log" ;;
*) sed -n '2,5p' "$0"; exit 2 ;;
esac
