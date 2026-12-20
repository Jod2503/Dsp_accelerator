# Configurable Fixed-Point DSP Accelerator using SKY130

This project explores the design of a configurable digital
signal processing accelerator using Verilog and the open-source
SKY130 CMOS technology.

The main objective is to understand the complete ASIC design
flow, from RTL development and functional verification to
synthesis and physical implementation, while exploring
techniques to reduce computational complexity and power consumption.

## Design Overview

The accelerator implements a programmable FIR filter using
signed 16-bit fixed-point arithmetic (Q1.15). The number of
filter taps, coefficients and decimation factor can be
configured at runtime without modifying the RTL.

Two architectures are included:

- Baseline architecture using a conventional serial MAC.
- Optimized architecture using coefficient symmetry,
  operand isolation and decimation-aware computation.

The purpose of implementing both architectures is to study
the trade-offs between power, performance and area (PPA).

## Specifications

| Parameter | Specification |
|---|---|
| Technology | SKY130 CMOS |
| Hardware description language | Verilog |
| Arithmetic | Signed Q1.15 |
| Data width | 16 bits |
| Accumulator width | 40 bits |
| Filter length | 1–32 programmable taps |
| Decimation factor | 1–16 |
| Target clock frequency | 10 MHz |
| Operating modes | General FIR, Symmetric FIR, Bypass |

## Tools

- Verilog – RTL design
- Python – Reference model and test vector generation
- Icarus Verilog – Functional simulation
- Yosys – Logic synthesis
- OpenLane and OpenROAD – Physical design
- SKY130 PDK – CMOS technology
- KLayout – Layout visualization

## Repository Structure

    rtl/            RTL source files
    tb/             Testbench
    model/          Python reference model
    verification/   Test vectors and verification scripts
    physical/       Physical design configurations
    scripts/        Automation scripts
    results/        Simulation and analysis results
    docs/           Design documentation

## Running the Project

Generate reference outputs and test vectors:

    make model

Run RTL simulation and benchmarks:

    make sim
    make bench

Perform logic synthesis:

    make synth

Run the physical design flow:

    make physical

The required tools and SKY130 PDK must be installed before
running the RTL and physical design stages.

## Preliminary Results

The optimized architecture reduces the number of MAC
operations by exploiting symmetric FIR coefficients and
avoiding unnecessary calculations during decimation.

| Configuration | Baseline MACs | Optimized MACs | Reduction |
|---|---:|---:|---:|
| General 32-tap FIR | 16384 | 16384 | 0% |
| Symmetric 32-tap FIR | 16384 | 8192 | 50% |
| Symmetric FIR with decimation by 4 | 16384 | 2048 | 87.5% |

These results represent analytical reductions in computational
operations for 512 input samples. Actual power and area savings
will be evaluated after physical implementation.

## Current Status

- RTL architecture developed
- Python reference model verified
- Testbench and verification vectors prepared
- SKY130 physical design configurations prepared
- RTL regression and synthesis pending
- Physical implementation and PPA analysis pending

## Future Work

- Complete RTL-to-GDSII implementation
- Perform post-layout timing and power analysis
- Compare baseline and optimized architectures
- Verify DRC and LVS
- Evaluate the accelerator on practical DSP applications

## Author

Joditya Roy  
B.Tech, Instrumentation and Control Engineering  
Netaji Subhas University of Technology (NSUT), Delhi
