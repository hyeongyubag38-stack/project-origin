# ORIGIN v1.0 — RTL prototype

Release scope: functional RTL simulation, not fabricated silicon or FPGA implementation.

## Specification
- 16 signed INT8 MACs, signed INT32 accumulation (modulo 2^32).
- Four 2x2 tiles; eight legal link masks: 0,1,2,3,4,8,12,15.
- One shared 1024-byte logical input memory; 64-bit host input.
- Matrix mode: 4xK times Kx4, K=1..64, two 512-byte banks, manual or automatic topology.
- Adaptive mode: independent 2xK times Kx2 jobs, four 256-byte slots, automatic allocation and adjacent helper Split-K.
- Logical internal bandwidth 4/8/16 bytes per clock. Mode changes only when both controllers are idle, including output consumption.
- Entry point: hardware/rtl/origin_top_v1.v. Dependencies: origin_mac_v08.v, origin_adaptive_b34.v, origin_topology_v1.v.
- Regression: .github/workflows/rtl-test.yml.

## Validation
User-reported CI logs: 96 top-level jobs, 12 mode phases, 30 splits, safe switching and output hold PASS. Benchmark: 48 configurations, 1152 jobs, exact matrix results PASS.

Total cycles (A fixed integrated, B independent policy, C static bandwidth policy, D ORIGIN):
| Workload | BW | A | B | C | D |
|---|---:|---:|---:|---:|---:|
|Dense|4|3353|6329|3353|3353|
|Dense|8|1841|3257|3281|1841|
|Dense|16|1841|1745|1745|1745|
|Burst|4|2135|889|2135|889|
|Burst|8|1625|834|2091|817|
|Burst|16|1625|834|1610|817|
|Sparse|4|2448|2374|2448|2374|
|Sparse|8|2412|2374|2445|2357|
|Sparse|16|2412|2374|2408|2357|
|Mixed|4|2135|2323|2135|1963|
|Mixed|8|1625|1881|2091|1585|
|Mixed|16|1625|1693|1610|1529|

D is fastest or tied in all 12 tested combinations (7 outright, 5 ties). Peak end-to-end useful MAC utilization 88.02%. Sparse BW8: B/D average latency 70.54/55.62 clocks, maximum 101/71, equal logical reads 3216 bytes. Dense BW16: D trades twice the logical reads for 5.21% fewer cycles than A.

## Reproduce
Run GitHub Actions ORIGIN RTL tests or from repository root:
```sh
iverilog -g2012 -s origin_benchmark_v1_tb -o /tmp/origin_benchmark_v1 hardware/rtl/origin_mac_v08.v hardware/rtl/origin_adaptive_b34.v hardware/rtl/origin_topology_v1.v hardware/rtl/origin_top_v1.v hardware/tests/origin_benchmark_v1_tb.v
vvp /tmp/origin_benchmark_v1
```

## Limitations
Comparisons are policies on the same RTL, not independently optimized hardware. A/C pad small jobs; B/D use independent tiles for small jobs. C is a simple static policy. Fixed-size host transfers, global mode drain, logical multiport memory and conservative grants limit efficiency. Reads count logical valid operands, not physical SRAM accesses. No synthesis, timing closure, area, power, FPGA or LLM integration verified. No claim of universal superiority or novel invention.

## Next
DEV-035: synthesis feasibility and resource analysis; then variable-length input packing, local topology control and physical memory design. Preserve v1.0 before changing RTL.
