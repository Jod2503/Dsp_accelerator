# Design specification (revision 1.0)

## Algorithm

Let x[n] and h[k] be signed integers in [-32768,32767], representing values scaled by 2^-15. A general FIR computes A[n]=sum(k=0..N-1) x[n-k] h[k]. History starts at zero. In symmetric mode h[k]=c[min(k,N-1-k)], so only ceil(N/2) unique coefficients are needed. The optimized engine computes (x[n-k]+x[n-(N-1-k)])c[k] for pairs, using the center sample once when N is odd.

A[n] is Q2.30-scale. Before saturation, r=sign(A) floor((abs(A)+16384)/32768). Saturate r to [-32768,32767] and set out_sat iff rounded r was outside that interval. Bypass is the exact input, not multiplication by 32767. A signed 17-bit pre-adder represents -65536..65534 and a signed 33-bit product is adequate. For N<=32, |A|<=32*(32768^2)=2^35, safely within signed 40 bits. Quantization/saturation happens only after the last term, so direct and paired integer sums are equivalent.

Only samples n=0,D,2D,... produce an output; all samples update history. This is FIR-then-downsample, not a polyphase implementation. For real signal decimation, choose a low-pass anti-alias filter consistent with the lower Nyquist frequency. Bypass+decimation does not supply anti-alias filtering.

## Port specification

All transfers occur on rising clk edges where valid AND ready are both 1. rst_n is synchronous active-low; hold low across at least one rising edge. While reset is asserted, interface readiness and output validity are masked.

| Signal | Direction | Width | Definition |
|---|---|---:|---|
| clk, rst_n | In | 1 each | Clock and synchronous reset |
| cfg_valid / cfg_ready | In / Out | 1 each | Configuration handshake |
| cfg_op | In | 2 | 0 write coefficient; 1 setup; 2 clear history; 3 invalid |
| cfg_addr | In | 5 | Coefficient index 0–31 |
| cfg_coeff | In | 16 | Signed Q1.15 coefficient |
| cfg_taps | In | 6 | N=1–32 (setup only) |
| cfg_mode | In | 2 | 0 general FIR, 1 symmetric, 2 bypass |
| cfg_decim | In | 5 | D=1–16 (setup only) |
| cfg_error | Out | 1 | One-cycle pulse after invalid config handshake |
| in_valid / in_ready | In / Out | 1 each | Input sample handshake |
| in_data | In | 16 | Signed Q1.15 sample |
| out_valid / out_ready | Out / In | 1 each | Output handshake |
| out_data | Out | 16 | Signed Q1.15 result |
| out_sat | Out | 1 | 1 when rounded value was clipped |
| out_index | Out | 32 | Accepted input index, modulo 2^32 |

Only valid/ready fields carry meaning during their corresponding transaction. Output data and flags must remain stable while out_valid=1 and out_ready=0. No output FIFO is included. Upstream must hold in_valid and the sample stable until accepted. Configuration takes priority over a simultaneous input request; the input may be held until cfg_valid deasserts. Configuration is accepted only when idle.

Set-up writes all three fields atomically, resets history, index and decimation phase, and preserves coefficients. Clear-history has the same clearing effect without changing settings. A coefficient write changes only that coefficient; for a new filter, load coefficients during idle, then issue setup before sending the new stream. Invalid setup is an error pulse and leaves state intact. Reset clears coefficient and history registers and selects bypass/1 tap/D=1. Symmetric mode ignores upper-half coefficient locations. It reflects the unique lower-half coefficients by definition.

## FSM and expected timing

- IDLE: accept one config or input. Update history on every accepted input.
- MAC: accumulate one term each clock. For symmetric optimized, use ceil(N/2) terms. Baseline always makes N terms for all non-bypass samples including discarded decimation outputs.
- OUTPUT: hold result until out_ready; no simultaneous new sample acceptance.
- Optimized discarded input returns to/retains IDLE immediately, while still updating history.

For a kept FIR sample accepted at edge e0, MACs occur at e1 through eM, output-valid asserts after eM. On immediate ready, consumes at eM+1; next input can accept at eM+2. Thus no-stall max input rate at D=1 is fclk/(M+2). At 10 MHz, N=32 baseline gives 294.1 ksample/s; optimized symmetric gives 555.6 ksample/s. These are calculated cycle-throughput limits, not STA-verified frequencies. Bypass emits after the accept edge; output consumes next edge. Decimation benchmark uses a conservative 64-cycle interval for both implementations.

## Optimization rationale and limitations

Shared MAC reduces datapath resources versus a fully parallel FIR; both implementations use shared MAC to isolate the additional effect of symmetry/skip/isolation. The baseline and optimized designs have identical functional definitions. Both have clock-enable-style conditional register updates, not integrated clock gating. The optimized multiplier inputs are forced to zero outside MAC, reducing unnecessary data activity but adding muxes; actual power must be evaluated. Symmetric pre-add hardware adds mux/adder area. History and coefficient memories infer registers rather than an SRAM macro and are not guaranteed area optimal. The design has one clock domain, no processor/bus wrapper, and is not a general programmable FFT or CPU.

## Verification

The vector generator uses an independent direct convolution with Python integers. Seed is 1302026. Functional test cases include default bypass; all lengths, modes and decimation values; impulse-like patterns; randomly signed coefficients/samples; min/max; midpoint rounding; clipping; config errors; coefficient write without reset; history reset; backpressure; in-flight reset and held-valid protocol directed checks in the TB. It checks paired arithmetic against direct for emitted symmetric samples. The bench has separate workload files.

This is high-quality directed/random verification, not exhaustive formal proof. The supplied bench must be run with both RTL targets and both mapped gate-level netlists. For an extension, add formal properties for no lost/duplicated results, input/config arbitration and stable output under backpressure, and test every N×mode×D combination with randomized RTL traffic. The independent software-only cross-check already covers all 1,536 valid configurations.
