# Physical implementation and energy evaluation protocol

## Reproducibility

Record OpenLane release, Yosys, OpenROAD, Magic, KLayout, Netgen and exact PDK version. Use sky130A/sky130_fd_sc_hd for both targets. Keep both runs, config.json, elaborated constraints and metrics. OpenLane 2's Classic flow is a convenient open-source flow; passing these checks does not replace foundry signoff or tapeout qualification.

## Stages and gates

| Stage | Required evidence |
|---|---|
| RTL simulation | PASS on all suite files and both architectures; inspect traces |
| Synthesis | Correct top, no unmapped cell or undriven-net errors; no unintended latches |
| Floorplan and PDN | Correct power/ground nets, adequate area, sane pins and utilization |
| Placement | Legal placement and acceptable congestion |
| CTS | Clock tree built; reset and clock paths understood |
| Routing | Detailed route complete, zero unresolved routing/antenna violations |
| Parasitic extraction/STA | Review setup and hold at all analyzed PVT corners; WNS >= 0, TNS=0; no unintended unconstrained paths |
| DRC | Zero unwaived violations in available DRC decks |
| LVS | No unmatched devices, pins or nets |
| Gate sim | Same self-checking bench using final mapped netlists and compatible cell models |
| GDS inspection | Correct macro top and hierarchy, power routing, no obvious geometry issues |

Review OpenLane final/metrics.json and all step logs. The initial clock period of 100 ns is conservative but **unverified**. Confirm generated SDC input/output budgets represent realistic external timing. The design assumes synchronous inputs; for integration into another domain, add CDC or asynchronous FIFO outside this macro. Never suppress timing on data paths to fake closure. Fix hold/setup violations, route congestion, or DRC errors and rerun the design. If tuning floorplan/density, record changes and use comparably optimized conditions. For a clean clock-period sweep try 100, 50, 25 ns in separate copies/configs, stop where setup or hold fails, and report best *closed* period at the declared corner. If the target is not achievable, report that honestly.

## Gate-level simulation

Locate the final unpowered netlist (often final/nl/<top>.nl.v) and the functional Verilog cell models for the exact same SKY130 library and PDK revision. Confirm that their module interfaces match the netlist; some PDKs require include directories or functional defines. Do not combine incompatible power-pin variants.

Example (replace path placeholders with the real local files):
```sh
scripts/gate_sim.sh optimized /path/to/dsp_optimized.nl.v /path/to/sky130_model.v
scripts/gate_sim.sh baseline /path/to/dsp_baseline.nl.v /path/to/sky130_model.v
python3 scripts/check_logs.py gate
```

Zero-delay gate simulation checks mapped function. It does not substitute for STA or SDF-annotated timing simulation. Where supported, use the final SDF and compatible simulator to repeat the benchmark with timing; note any unmodeled glitches.

## Power methodology

1. Use the exact post-route netlist, matching Liberty corner, extracted SPEF and SDC.
2. Run the gate-level benchmark for each architecture with the same 10 MHz clock, sample sequence and 64-cycle spacing. The file contains a 64-input warm-up followed by 512 input transactions. VCD begins after warm-up and ends at the end of the fixed-duration benchmark. Check the 512*64*100 ns trace window (3.2768 ms), time unit and input/output counts.
3. Read the gate-level VCD using OpenSTA/OpenROAD, not the RTL VCD. Confirm correct scope and high annotation coverage; inspect warnings. Missing activity may materially change estimates. The script is a template because actual netlist/liberty/SPEF paths depend on the installation. Example:
```sh
export LIBERTY=/actual/corner.lib
export NETLIST=/actual/dsp_optimized.nl.v
export TOP=dsp_optimized
export SDC=/actual/dsp_optimized.sdc
export SPEF=/actual/corner.spef
export VCD="$PWD/results/gate_optimized_symmetric32_d4.vcd"
sta scripts/power.tcl | tee results/power_optimized_symmetric32_d4.log
```
Use the appropriate OpenSTA executable in the OpenLane/OpenROAD environment. Confirm report units and log corner/voltage/temperature. If multiple Liberty files, provide a Tcl list with proper quoting. Gate-level traces without timing can miss glitch activity; label the result as a modeled estimate. Use identical analysis methodology for baseline and optimized.

4. Record internal, switching and leakage power separately (total is sum). Convert all to W before calculating. Under a stable measurement interval T and N emitted outputs:

- Energy per accepted sample = P_total*T/N_inputs.
- Energy per emitted result = P_total*T/N_outputs.
- Energy reduction = 100*(E_base-E_opt)/E_base.
- At matched output rate, use the same duration and emitted result count for both targets.

For D=4, there are 128 emitted outputs per 512 input samples; compare D=4 baseline with D=4 optimized, not with D=1 workloads. Clock-tree/leakage and history registers consume energy even when MAC is skipped. Treat negative energy reduction as a legitimate result, not a failure to hide.

Reference: OpenSTA gate-level VCD and extracted parasitics example:
https://github.com/The-OpenROAD-Project/OpenSTA/blob/master/doc/Examples.md

## Results table

Fill results/ppa_template.csv only with actual extracted metrics. Record exact report paths, units and corners. Include design area and standard-cell area (different metrics), setup/hold slack, DRC/LVS, gate sim status, bench clock and sample rate, throughput latency, total power and energy/result. Repeat power at the same clock even if one architecture closes at a higher clock. A second experiment can compare each design at its own closed high-performance point, but label those operating conditions clearly.
