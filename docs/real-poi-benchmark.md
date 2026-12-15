# Real POI nearby-search benchmark

**Data: © OpenStreetMap contributors, ODbL 1.0.** The externally held
snapshot and the derived query centers are not included in this repository or
the package. Obtain and retain them separately under their applicable license.

The fixed snapshot contains 4,868 named POIs from Xiamen. Its SHA-256 is
`ed97300e15168079c561706b0473a373a9254a3bb111f3cf152d094a7a04d1b8`;
the 10-center, three-radius query set has SHA-256
`c9c4cdd29c93c722230e3aa954cd5f5cdc7b1717a7ccf31730e7622425e5c4a7`.
The external reference truth has SHA-256
`3246744776a88f4c103b3a6933b7aaf79266cebc163fdc17e83f3751db10a227`.
The Go S2 reference is `060cd74ed0c3091d6976a8b79cdc9b7313294aa4`.

## Method and correctness

On 2026-12-15, Apple M5/macOS 27.2 arm64 used MoonBit
`moon 0.1.20261207 (454d7df)` / `moonc v1.0.0-rc2+ca74ebe6d`, Go
`go1.27.5 darwin/arm64`, and Python 3.12.13. Benchmark source commit was
`5a6f20851853dfdd0f4063d8a3e492e7214f38b0`; Python 3.9.6 also completed a
separate correctness run. All compared engines were native executables.

The driver checks the dataset, query set, and truth hashes before use, checks
the record count, and fails if input is missing or incorrect. It reads the
external JSONL and passes only numeric coordinates to the child process;
the saved result and diagnostic files remain outside the repository. The
brute-force executable scans all points, while Go S2 and MoonBit use sorted
leaf CellIds, a covering cap, range binary search, and exact filtering. Both
use levels 0–20, level modulus 1, maximum 8 cells, and cap padding
`max(1 m, 0.001 × radius)`; the filter itself uses the unpadded radius.
Distance is `6371010.0 × atan2(||p × q||, p · q)` on unit vectors, with
inclusive `distance <= radius`.

For every run, all **30/30** result ID hashes and counts matched the external
truth, and both candidate-stage and final missed counts were zero. An
independent Python brute-force calculation checked all reference result
hashes and min/max distances. A separate diagnostic pass compared every
evaluated distance with the independent calculation: the largest absolute
error was `1.379e-9 m` (brute), `1.342e-9 m` (Go), and `6.803e-10 m`
(MoonBit), below the required `1e-6 m`. The subsequent `final-71161c6/`
run at the then-current clean HEAD also matched all 30 queries with zero misses.

## Measurements

Five process runs of each implementation were rotated after three warmup
rounds within each process. Each run timed 30 repetitions of the 30 queries;
each timing encloses the nearby-search call, including cover generation,
candidate collection, and precise filtering, but excludes diagnostic output.
QPS is count divided by the sum of those per-query durations. The table shows
the median of five runs, with each QPS range in parentheses; latency columns
are medians of the per-run nearest-rank percentiles, and max is the largest
observed sample across all runs. Each all-radius run has 900 query samples.

| Implementation | Radius | QPS median (min–max) | P50 µs | P95 µs | P99 µs | max µs |
|---|---|---:|---:|---:|---:|---:|
| Brute force | all | 7,800 (7,745–7,853) | 126.00 | 141.25 | 148.25 | 301.00 |
| Brute force | 500 m | 8,067 (7,996–8,119) | 123.08 | 131.04 | 139.67 | 178.04 |
| Brute force | 2 km | 7,894 (7,837–7,972) | 125.42 | 135.92 | 140.58 | 191.58 |
| Brute force | 5 km | 7,464 (7,424–7,495) | 133.21 | 144.58 | 155.04 | 301.00 |
| Go S2 | all | 35,101 (34,693–35,453) | 15.33 | 78.33 | 115.75 | 251.71 |
| Go S2 | 500 m | 80,296 (77,996–80,460) | 10.17 | 20.75 | 33.54 | 72.92 |
| Go S2 | 2 km | 44,600 (43,137–45,715) | 15.12 | 42.17 | 79.88 | 116.67 |
| Go S2 | 5 km | 19,692 (19,670–20,183) | 38.00 | 95.12 | 138.75 | 251.71 |
| MoonBit S2 | all | 9,756 (9,653–9,910) | 98.83 | 134.75 | 158.50 | 232.71 |
| MoonBit S2 | 500 m | 10,338 (10,209–10,486) | 95.21 | 107.75 | 131.79 | 232.71 |
| MoonBit S2 | 2 km | 10,387 (10,285–10,524) | 93.00 | 114.62 | 124.42 | 209.67 |
| MoonBit S2 | 5 km | 8,734 (8,650–8,901) | 109.12 | 150.58 | 160.04 | 225.96 |

| Implementation | File load ms median (min–max) | Build index ms median (min–max) | End-to-end with diagnostics ms median (min–max) | Peak RSS bytes (MiB) |
|---|---:|---:|---:|---:|
| Brute force | 12.696 (12.508–14.704) | 0.000041 (0.000041–0.000042) | 165.817 (164.699–166.487) | 9,928,704 (9.469) |
| Go S2 | 13.507 (12.731–13.777) | 0.431 (0.423–0.549) | 51.811 (50.236–52.329) | 10,502,144 (10.016) |
| MoonBit S2 | 13.511 (12.031–15.730) | 5.123 (5.063–5.192) | 132.767 (130.394–135.984) | 4,063,232 (3.875) |

The loader is the shared Python driver's JSONL read, SHA validation, JSON
decode, and argument preparation; children then parse their numerical inputs.
Index time begins after that parsing and brute force builds no index. The
end-to-end column adds file load to full child wall time, including warmup,
30 timed query rounds, and the diagnostic pass and serialization; different
candidate counts mean it is not an equivalent-work latency comparison.
Peak RSS is a separate macOS `/usr/bin/time -l` process-peak measurement,
including child input parsing, index, query, and diagnostics but excluding the
Python driver's memory. It is not a per-stage allocation count.

## Coverage tradeoff

Sampling a separate MoonBit run identified cell UV-bound calculations and
allocation/drop activity inside covering as substantial hotspots. We tested
`max_cells=16` and `max_cells=8` in the same five interleaved rounds, without
changing the exact predicate or input. MoonBit all-query QPS rose from 7,676
(7,570–7,829) to 9,756 (9,653–9,910), while Go rose from 30,276
(29,267–30,655) to 35,101 (34,693–35,453). MoonBit average candidates rose
from 544.13 to 599.80 and micro-average false-positive rate from 31.30% to
37.68%; Go rose from 518.00 to 590.30 and from 27.84% to 36.68%.
The brute-force scan examines all 4,868 points and its analogous rejection
fraction is 92.32%. The speedup is a choice for this workload, not a universal
coverer optimization; the different valid coverings do different work.

## Reproduction

Install MoonBit, Go, and Python 3 on `PATH`. Supply the hash-locked dataset,
query set, and reference truth separately, and choose a fresh output directory
outside the checkout. For example, set `DATASET`, `QUERY_SET`, `TRUTH`, and
`RESULTS` to your local paths, then run:

```sh
mkdir -p _build/m8
moon build --target native --release
(cd tools/s2-oracle-go && go build -o ../../_build/m8/go-m8 ./cmd/m8)
python3 -B scripts/m8-real-poi.py --dataset "$DATASET" --query-set "$QUERY_SET" \
  --truth "$TRUTH" --go _build/m8/go-m8 --output "$RESULTS" --repeats 30 --rss
```

The driver checks all three hashes and the point count; it does not substitute
synthetic data. `--cover-cells` and `--compare-cells` select the interleaved
coverage limits. The fresh output directory must be outside the checkout and
inside its enclosing project root; it preserves per-query latency and
diagnostic records. `--rss` uses macOS `/usr/bin/time -l`.
