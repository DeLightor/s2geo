# Local benchmarks

- **Library code under test:** `6fcad93004e609db7b6abfc737241bf16682a4af` (M4; the M5 harness and documentation are later additions). No core library source was changed for this measurement.
- **MoonBit:** `moon 0.1.20261207 (454d7df 2026-12-07)`, `moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`, `moonrun 0.1.20261207 (454d7df 2026-12-07)` (`moon version --all`).
- **Go:** `go version go1.27.5 darwin/arm64`; `golang/geo` pinned to `060cd74ed0c3091d6976a8b79cdc9b7313294aa4`.
- **Host:** Apple M5, 16 GiB RAM, macOS 27.2 arm64; measured 2026-12-12 on one local machine.
- **Reproduce from the repository checkout:** source your locked toolchain environment, then run `bash scripts/run-benchmarks.sh`. The competition workspace provides `ops/toolchain-env.sh` outside the repository. The script builds the native, JS and Wasm-GC release targets and the pinned Go reference; it prints all measurements and checksums.

## Microbenchmarks

Five timed process invocations per case after one warmup; table shows median wall time and iterations divided by median. Each process also performs setup and prints a checksum, so short tests include startup and setup costs. Both native programs run the same fixed inputs and iteration counts; these are batches, not isolated CPU instruction timings.

| Work per iteration | Iterations | MoonBit median ms | MoonBit ops/s | Go median ms | Go ops/s |
|---|---:|---:|---:|---:|---:|
| LatLng to level-30 CellId | 100,000 | 203.479 | 491,450 | 5.287 | 18,915,513 |
| Token encode/decode, parent and edge neighbors | 100,000 | 71.042 | 1,407,619 | 16.562 | 6,037,812 |
| Normalize five cells with duplicates and ancestry | 10,000 | 2.704 | 3,698,509 | 2.758 | 3,625,980 |
| Difference and intersection of two normalized unions | 10,000 | 28.544 | 350,333 | 7.148 | 1,399,033 |
| Cover a 3° cap | 1,000 | 94.073 | 10,630 | 16.242 | 61,571 |
| Cover a 6° × 8° rectangle | 1,000 | 99.940 | 10,006 | 25.227 | 39,640 |

The first five checksum pairs agreed (respectively `169966984701125990`, `0`, `30000`, `570000`, `16000`). Rectangle covering returned 16 cells per iteration in MoonBit and 13 in Go, so the checksums were `16000` and `13000`; different valid coverings entail different work. The coverers use levels 0–12 and a target of 16 cells, but their algorithms and rectangle intersection conservatism differ. This is a comparison of these implementations and inputs, not an equivalent-work speed ratio or a universal result. On this run Go was faster on five cases; normalization was close enough that startup and noise make its small difference inconclusive. The MoonBit implementation includes checked constructors and deterministic reference-compatible arithmetic; this harness does not isolate their costs.

## End-to-end scenarios

Native release binaries, one warmup and five timed whole-process runs; the median includes startup, data generation, candidate filtering, validation and output.

| Scenario | Median ms | Individual samples ms |
|---|---:|---|
| `s1_viewport_dateline` | 9.902 | 16.008, 11.854, 9.902, 8.571, 8.588 |
| `s2_cap_radius_search` | 11.052 | 17.933, 13.887, 11.052, 9.731, 8.391 |
| `s3_multi_res_rollup` | 14.867 | 14.600, 14.867, 17.039, 16.073, 14.317 |

## Release output sizes

Measured files are the linked `examples/minimal` executables, not the whole library in isolation; they include reachable library code and runtime and are subject to tree shaking. Compression is `gzip -9 -c` of the file bytes.

| Target | Raw bytes | gzip -9 bytes |
|---|---:|---:|
| JS | 87,212 | 14,645 |
| Wasm-GC | 25,814 | 11,520 |

These are local snapshots, not CI performance guarantees. Machine load, compiler and runtime versions, input distribution, startup, cache state and output differences affect results. No confidence interval, memory or allocation measurements were collected; repeat on the intended deployment platform before choosing a backend.
