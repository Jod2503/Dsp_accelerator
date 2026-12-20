# Configurable fixed-point DSP accelerator in SKY130 CMOS

**Project:** Design and RTL-to-GDSII Implementation of an Energy-Efficient, Configurable Fixed-Point DSP Accelerator in SKY130 CMOS Technology

This package implements a programmable 1–32-tap FIR/decimation digital ASIC macro with signed Q1.15 arithmetic. The optimized implementation folds symmetric terms into a pre-adder, skips unnecessary output calculations during decimation, and isolates multiplier inputs outside valid MAC operations. A direct serial-MAC baseline is included for controlled PPA comparison.

## Evidence status (read this before using the project on a résumé)

- **Executed:** independent Python integer reference, all 1,536 valid length/mode/decimation combinations in the separate software cross-check, symmetric-convolution equivalence assertions for emitted symmetric samples, directed rounding/saturation assertions, sample demo, generated reference vectors and analytical MAC work counts.
- **Written but not executed in the authoring environment:** Verilog regression and synthesis, two OpenLane physical runs, physical verification and activity-based power estimation. Icarus Verilog, Yosys, OpenLane/OpenROAD and the SKY130 PDK were not installed in that environment.
- **Not included/claimed:** actual GDSII, timing closure, DRC/LVS results, measured area, energy or power savings, fabricated silicon.
- "Energy-efficient" is the design objective; the mathematical operation-count reduction is not a measurement of energy.

## 1. Architecture

```text
 configuration port ──► tap count, mode, decimation, coefficient registers
                                     │
 samples ──► 32-word history ──► address/phase control
                                     │
                       ┌─────────────┴────────────┐
                       │ direct OR symmetric pair │
                       │ signed 17-bit pre-adder  │
                       └─────────────┬────────────┘
                                     ▼
                     operand isolation / one multiplier
                                     ▼
                       40-bit serial accumulator
                                     ▼
                        signed rounding + saturation
                                     ▼
                    output valid/ready, flag, sample index
```

| Item | Specification |
|---|---|
| Process target | sky130A, sky130_fd_sc_hd |
| Initial core clock | 10 MHz (100 ns), not claimed Fmax |
| Input and coefficient format | signed 16-bit Q1.15 |
| Output | Q1.15, nearest ties away, saturating |
| Tap count | 1–32 runtime programmable |
| Modes | general FIR, symmetric FIR, bypass |
| Decimation | 1–16, emit sample indexes 0,D,2D,... |
| MAC | signed 17×16 product, 40-bit accumulator |
| Interface | synchronous valid/ready, active-low synchronous reset |
| RTL | synthesizable Verilog, no generated clocks |
| Benchmark | 512 measured sample transactions, input interval 64 clocks |

Read [design specification](docs/DESIGN.md) for the precise interface, fixed-point math, state transitions and throughput.

## 2. Start on Windows (your 16 GB ASUS laptop)

Use Windows 11/10 WSL2 Ubuntu and Docker Desktop. Keep the project inside Ubuntu's home directory rather than running intensive P&R from /mnt/c.

1. Install WSL2 from an administrator PowerShell:

```powershell
wsl --install -d Ubuntu
```

2. Restart if requested, then open Ubuntu and finish its user setup.
3. Install Docker Desktop from https://docs.docker.com/desktop/setup/install/windows-install/ and enable WSL2 engine and Ubuntu integration.
4. In Ubuntu:

```sh
sudo apt update
sudo apt install -y python3 python3-venv make iverilog yosys unzip
mkdir -p ~/vlsi
cd ~/vlsi
```

Copy the downloaded ZIP into this directory (use Windows Explorer's WSL share, or copy from /mnt/c/Users/YOUR_USER/Downloads). Extract:

```sh
unzip SKY130_DSP_Accelerator.zip
cd SKY130_DSP_Accelerator
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install --upgrade pip
python3 -m pip install matplotlib openlane
docker --version
python3 -m openlane --dockerized --smoke-test
```

The official Windows installation guide uses WSL2/Docker: https://openlane2.readthedocs.io/en/stable/getting_started/common/docker_installation/installation_win.html

If the smoke test fails, do not attempt the ASIC flow yet. Follow the current installation guide, record the exact tool versions, and resolve installation before design debugging. Add disk space for the Docker image, PDK and run data.

## 3. Run the golden model and verification

```sh
make model
```

The Python reference is independent of the serial datapath. It evaluates full convolution using arbitrary-precision integer arithmetic. It writes:
- verification/functional.txt (directed and seeded randomized stimulus/expected results)
- verification/general32.txt, symmetric32.txt, symmetric32_d4.txt (matched benchmarks)
- results/model_verification.json (counts and analytical MAC operations) and software_crosscheck.json (independent software cross-check)
- results/demo_samples.csv, demo_coefficients.json and dsp_demo.png (filter demonstration)

```sh
make sim
make bench
python3 scripts/check_logs.py rtl
```

Require PASS for both architectures and all four regression suites per architecture. Benchmark checks compare outputs, saturation flags, original sample timestamps, latency and count; the functional regression also exercises backpressure, reset and invalid configurations. VCDs are RTL activity traces suitable for functional debugging, **not** accurate post-layout power by themselves.

```sh
make synth
```

Inspect results/yosys_baseline.log and results/yosys_optimized.log. These are generic synthesized counts, not placed cell area.

## 4. Implement the macro using OpenLane 2

Confirm the smoke test, then:

```sh
make physical
```

Equivalently, run one at a time:

```sh
python3 -m openlane --dockerized --pdk sky130A physical/baseline/config.json
python3 -m openlane --dockerized --pdk sky130A physical/optimized/config.json
```

Both configs use the same clock and initial utilization. The supplied configs are starting points, not proven closure recipes. OpenLane Classic normally runs synthesis, floorplanning, placement, CTS, routing, extraction and layout verification.

Expected output is under physical/{baseline,optimized}/runs/<run>/final/. Confirm the real run path; do not assume a run is successful simply because GDS exists.

Open layout, for example:
```sh
python3 -m openlane --dockerized --last-run --flow openinklayout physical/optimized/config.json
```

Official flow and output structure: https://openlane2.readthedocs.io/en/stable/getting_started/newcomers/index.html

See [physical closure and power protocol](docs/PHYSICAL.md) for the full acceptance checklist and fair comparison procedure. No I/O ring, ESD, package, analog frontend or manufacturing qualification is claimed. This is a digital hard macro.

## 5. Record results honestly

Use results/ppa_template.csv to enter verified post-route metrics. Evaluate the general, symmetric and symmetric + decimation workloads separately. Compare energy/output only for the same workload and output rate across the two architectures.

The analytical work counts for 512 inputs show the algorithmic opportunity:

| Workload | Baseline MACs | Optimized MACs | Reduction |
|---|---:|---:|---:|
| General 32-tap, D=1 | 16384 | 16384 | 0% |
| Symmetric 32-tap, D=1 | 16384 | 8192 | 50% |
| Symmetric 32-tap, D=4 | 16384 | 2048 | 87.5% |

These are calculated MAC operations, **not measured dynamic-energy reductions**. History/clock activity, pre-adder/mux cost, routing, and leakage still matter.

## 6. Portfolio deliverables

Once the physical flow is actually complete, publish a GitHub repository with this source, exact tools and PDK revision, a block diagram, regression logs, annotated physical layout, constraints, final GDSII and a table comparing area/timing/power/energy/output. Include what failed and why. Demonstrate that runtime coefficient programming changes the filter without RTL resynthesis.

A defensible internship discussion is worth more than a large scope. Explain fixed-point width bounds, signed arithmetic, hard macro vs chip, MAC reuse vs parallel throughput, coefficient symmetry, the decimation validity condition and why simulated power is not measured silicon power.

## Repository map

- rtl/: common core and two top-level wrappers
- model/: independent golden arithmetic and filter demo
- verification/: generated vectors and generator
- tb/: common self-checking RTL/gate testbench
- physical/: independent OpenLane configurations
- scripts/: gate simulation, activity-based power template, regression summary validation
- docs/: design specification and physical experiment protocol
- results/: model-generated evidence and unfilled PPA template

Do not submit this as completed RTL-to-GDSII until you have your actual RTL and physical regression outputs.
