# Differential report

- **Code under test:** `8283dbabbf6d9e2bec89e74f75c5e662978ea70c` (M4 scenario and gate code; later documentation-only commits do not alter it).
- **MoonBit:** `moon 0.1.20261207 (454d7df 2026-12-07)`; `moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`; `moonrun 0.1.20261207 (454d7df 2026-12-07)`.
- **Reference:** `github.com/golang/geo` commit `060cd74ed0c3091d6976a8b79cdc9b7313294aa4` (pinned in `tools/upstream.lock`).
- **Host:** macOS Darwin 27.2.0, arm64, Apple Silicon. Measurements below are not portability claims for other Go architectures.
- **Reproduce:** load the pinned MoonBit and Go toolchain environment, then from the repository root run:

```sh
for tier in L1 L2 L3; do python3 -B scripts/diff_gate.py --tier "$tier" --seed 20261212 --targets native,js,wasm-gc || exit; done && bash scripts/matrix-verify.sh
```

The differential gate also runs its own self-tests. The scenario gate checks the native executable output and JSON; the scenario unit tests are included in `moon test --target native`, `--target js` and `--target wasm-gc`.

## Results, seed 20261212

| Tier | Input and checks | native | js | wasm-gc |
|---|---|---|---|---|
| L1 | 1,000 vectors, 12 invalid inputs; 11 opcodes, 11,012 oracle requests | 1,000/1,000 + invalid pass | 1,000/1,000 + invalid pass | 1,000/1,000 + invalid pass |
| L2 | 600 each of Cell, Cap, union and rectangle; 11 invalid assertions; 3,008 requests/responses and 8 persistent vectors | 2,400/2,400 + invalid pass | 2,400/2,400 + invalid pass | 2,400/2,400 + invalid pass |
| L3 | 31 cap/rectangle covering cases; structure, bounds, sample and budget checks | exact 17; different but valid 14; violation 0 | exact 17; different but valid 14; violation 0 | exact 17; different but valid 14; violation 0 |

For each L3 backend the run also recorded three expected resource-limit cases and zero reference failures. Each case sampled centers and four vertices of 384 level-3 cells, plus region boundary samples. “Different but valid” means the gate accepted the structure and its finite samples; it is not a proof of coverage over every point of the sphere.

| High-risk boundary | Evidence exercised | Interpretation |
|---|---|---|
| Six faces, corners and 45° seams | L1 face/IJ, point and neighboring-cell vectors; fixed face-corner regression | IDs and hierarchy are compared exactly; Go arm64 rounding policy is reproduced at the recorded corner. |
| Poles and ±180° | L1/L2 persistent boundaries, L3 region samples, S1 1,020 fixed points | S1 checks both dateline and Arctic rectangles against every input point. |
| Cap edge tangency | L3 persisted face-0 case and MoonBit regression | Pinned Go returns false even though both shapes contain the point; the conservative predicate returns true. |
| Near-unit center | M3 explicit tangency regression | Center length error is included in the conservative predicate margin. |
| Union centroid cancellation | L2 persistent four-ID vector and per-constituent containment | Axis and derived height use the condition-aware comparison below, not bitwise equality. |
| Minimum level versus soft cell target | S1 normal and level-6/max-4 covers | The measured extreme covers contain 868 cells in total, respecting minimum level while exceeding the soft target. |

The S2 radius example uses 2,000 deterministic POIs and three 300 km queries, including points 0.1 km inside and outside each radius. It compares every match and the first ten sorted results against a full spherical-distance scan; this run reports 15 matches and no missed IDs. S3 uses 5,000 deterministic events; all four rollup levels preserve total weight 15,000 and per-event difference/intersection identities hold. These are finite synthetic workloads, not performance benchmarks.

## Cross-architecture reference exactness

The exact-match comparison above is only valid against the same Go architecture as
the reference host. Measured 2026-12-12 with the pinned toolchains and `--seed 20261212`:

| Oracle built for | L1 result | Notes |
|---|---|---|
| `darwin/arm64` (documented reference host) | 1000/1000, 12 invalid inputs | matches the table above |
| `darwin/amd64` (Rosetta) | 984/1001, 17 mismatches | same failures as the `ubuntu-latest` CI job |

The 17 mismatches are CellIDs for random points that land within floating-point
noise of a cell boundary; the MoonBit port reproduces Go's **arm64** rounding
policy, so an amd64 oracle disagrees on those points while agreeing on the other
984. Go's `math.Sin`/`Cos`/`Atan2` have architecture-specific implementations, so
this is a property of the pinned reference, not of the port. The differential job
in CI therefore runs on an arm64 (`macos-latest`) runner; the `ubuntu-latest` matrix
jobs still verify build, test and behaviour on x86_64 for everything that is not
compared bit-exactly.

Reproduce:

```sh
GOOS=darwin GOARCH=amd64 python3 -B scripts/diff_gate.py --tier L1 --seed 20261212 --targets native,js,wasm-gc
```



## Numeric contracts and differences

L1 compares IDs, tokens, levels, hierarchy, ranges, neighbors and booleans exactly. The L1 center coordinate limits are `3e-12` degrees and point-coordinate limit `2e-15`. For the ill-conditioned union cap, the L2 gate computes per-axis tolerances from the measured condition number, bounded between `1e-14` and `1e-9`, then bounds derived height difference by `1e-14 + 1.01 * dc`, where `dc` is the observed axis displacement. Other cap and cell height and rectangle thresholds remain `1e-14`. The gate also checks the normalized constituents' cap and rectangle containment independently. The pinned-reference tangency false negative is an intentional conservative difference, not an exact-match regression.

Coverage options treat `max_cells` as a soft target when `min_level` requires more cells. `CoverageBudget` caps candidates, output and steps in the covering path and signals `ResourceLimit`; union denormalization has a 100,000-output cap. Union normalization and general set algebra do not have a unified total-work budget. `LatLngRect.may_intersect_cell` uses a conservative bounding rectangle, allowing false positives; a conservative bound comparison alone is not a complete geometric containment proof.

## Non-goals

These finite tests do not establish formal coverage over all spherical inputs, cross-architecture floating-point identity, production throughput, memory bounds for every union operation, or superiority over other spatial libraries. The examples use generated data and are demonstrations rather than a real-world geographic dataset.
