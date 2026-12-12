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

**Cause, measured directly.** Building the *same pinned Go source* for both
architectures and asking both binaries the identical questions yields 17 different
leaf CellIDs out of 1000 — the reference disagrees with itself. Go's
`math.Sin`/`Cos`/`Atan2` and FMA selection differ between arm64 and amd64, and the
MoonBit port reproduces Go's **arm64** evaluation, so an amd64 oracle differs on
those points while agreeing on the other 983. All 17 are cube-face-corner inputs
(`lat = ±35.264389682754654`, `lng = ±45°, ±135°`) or their one-ULP neighbours;
no random point is affected. Both answers are adjacent level-30 cells
(checked in both directions with `all_neighbors`), i.e. the point lies on the edge
they share.

**How the gate handles it (architecture-independent, no recorded IDs).** For every
point the gate asks the reference for the leaf CellID at `lat ± 1 ULP` and
`lng ± 1 ULP`. If any of those four answers differs from the answer at the point
itself, the point is *reference-unstable*: the pinned reference already flips its
own answer inside a rounding step, so it cannot serve as a bit-exact oracle there.
Those points are then asserted as **membership of the leaf CellID or one of its
level-30 neighbours**, and the eight leaf-derived opcodes are skipped for them; the
three encoding opcodes (`face_pos_level`, `face_ij`, `point_to_cellid`) are still
asserted exactly. Because the predicate is computed by whichever oracle is running,
the same test file passes on both architectures:

| Oracle | boundary-sensitive points | L1 result |
|---|---|---|
| `darwin/arm64` | 59 of 1000 (all fixed corner inputs) | 1000/1000 pass |
| `darwin/amd64` | 63 of 1000 (all fixed corner inputs) | 1000/1000 pass |

All 917 random points are reference-stable and keep the full exact-match
assertion; the relaxation is confined to the deliberately constructed corner,
pole and ±180° inputs. L2 and L3 pass unchanged on both architectures. The
differential job therefore runs on `ubuntu-latest`, and the `macos-latest` matrix
jobs continue to verify the MoonBit targets natively on arm64.

Reproduce:

```sh
python3 -B scripts/diff_gate.py --tier L1 --seed 20261212 --targets native,js,wasm-gc                    # arm64 oracle
GOOS=darwin GOARCH=amd64 python3 -B scripts/diff_gate.py --tier L1 --seed 20261212 --targets native,js,wasm-gc   # amd64 oracle
```



## Numeric contracts and differences

L1 compares IDs, tokens, levels, hierarchy, ranges, neighbors and booleans exactly. The L1 center coordinate limits are `3e-12` degrees and point-coordinate limit `2e-15`. For the ill-conditioned union cap, the L2 gate computes per-axis tolerances from the measured condition number, bounded between `1e-14` and `1e-9`, then bounds derived height difference by `1e-14 + 1.01 * dc`, where `dc` is the observed axis displacement. Other cap and cell height and rectangle thresholds remain `1e-14`. The gate also checks the normalized constituents' cap and rectangle containment independently. The pinned-reference tangency false negative is an intentional conservative difference, not an exact-match regression.

Coverage options treat `max_cells` as a soft target when `min_level` requires more cells. `CoverageBudget` caps candidates, output and steps in the covering path and signals `ResourceLimit`; union denormalization has a 100,000-output cap. Union normalization and general set algebra do not have a unified total-work budget. `LatLngRect.may_intersect_cell` uses a conservative bounding rectangle, allowing false positives; a conservative bound comparison alone is not a complete geometric containment proof.

## Non-goals

These finite tests do not establish formal coverage over all spherical inputs, cross-architecture floating-point identity, production throughput, memory bounds for every union operation, or superiority over other spatial libraries. The examples use generated data and are demonstrations rather than a real-world geographic dataset.
