#!/usr/bin/env bash
# Gate-level regression; use compatible SKY130 functional cell models.
# Usage: scripts/gate_sim.sh optimized path/to/final/nl/dsp_optimized.nl.v \
#        path/to/verilog_model.v [...additional model files]
set -euo pipefail
if (( $# < 3 )); then echo "Architecture, netlist and cell model file(s) required" >&2; exit 1; fi
arch=$1; netlist=$2; shift 2
case "$arch" in baseline|optimized) ;; *) exit 2 ;; esac
mkdir -p build results
# Some PDK model versions need additional include directories/defines;
# pass IVFLAGS accordingly. Do not use power-pin netlist with no-power-pin models.
# shellcheck disable=SC2086
iverilog -g2012 -s tb_dsp -DDUT=dsp_"$arch" ${IVFLAGS:-} -o build/gate_"$arch" "$netlist" "$@" tb/tb_dsp.v
vvp build/gate_"$arch" +VECTORS=verification/functional.txt > results/gate_"$arch".log
grep '^PASS' results/gate_"$arch".log
for bench in general32 symmetric32 symmetric32_d4; do
    vvp build/gate_"$arch" +VECTORS=verification/"$bench".txt +VCD=results/gate_"$arch"_"$bench".vcd > results/gate_"$arch"_"$bench".log
    grep '^PASS' results/gate_"$arch"_"$bench".log
done
