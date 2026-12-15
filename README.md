# s2geo

[![CI](https://github.com/DeLightor/s2geo/actions/workflows/ci.yml/badge.svg)](https://github.com/DeLightor/s2geo/actions/workflows/ci.yml)

Pure MoonBit spherical cell indexing and bounded region coverings, based on the S2 cell hierarchy and checked against a pinned Go S2 reference. It supports native, JavaScript and Wasm-GC targets.

![Cross-dateline viewport and its covering cells](docs/assets/s1-dateline-covering.svg)
![A spherical radius query at a cube-face edge](docs/assets/s2-cap-radius-covering.svg)

These static diagrams come from actual `s2geo` covering cell vertices; their renderer is `scripts/render-svg-assets.py`. The edges are shown as straight segments in an equirectangular projection. The date-line cells are split and closed at ±180°.

## Installation

Version **0.1.0** is published on [mooncakes.io](https://mooncakes.io/docs/#/DeLightor/s2geo) and contains the core library for native, JavaScript and Wasm-GC. The current source checkout also contains subsequent optimizations, examples, the offline comparison map and verification scripts; these are not all part of the published package. Add the published version to an existing MoonBit module:

```sh
moon add DeLightor/s2geo
```

That records the dependency in `moon.mod`:

```moonbit
import {
  "DeLightor/s2geo@0.1.0",
}
```

Then import it from the package that uses it (`moon.pkg`):

```moonbit
import {
  "DeLightor/s2geo",
}
```

## Start in 60 seconds

Either add the dependency as shown above, or run the included example from a source checkout:

```sh
moon run examples/minimal --target native
```

The core of [`examples/minimal`](examples/minimal/main.mbt) is:

```moonbit
let ll = @s2geo.LatLng::from_degrees(31.23, 121.47).unwrap()
let id = @s2geo.CellId::from_lat_lng(ll)
let size = @s2geo.Angle::from_degrees(2.0).unwrap()
let rect = @s2geo.LatLngRect::from_center_size(ll, size, size)
let opts = @s2geo.CoverOptions::new(0, 8, 1, 8).unwrap()
let coverer = @s2geo.RegionCoverer::new(opts, @s2geo.CoverageBudget::default())
let covering = coverer.cover_rect(rect).unwrap()
```

From a source checkout with MoonBit, Python 3 and Go on `PATH`, `bash scripts/matrix-verify.sh` runs the minimal example and all three scenario gates. Examples and verification scripts are excluded from the published package.

## Common tasks

Encode a point and inspect its parent and four edge neighbors:

```moonbit
let ll = @s2geo.LatLng::from_degrees(31.23, 121.47).unwrap()
let leaf = @s2geo.CellId::from_lat_lng(ll)
let parent = leaf.parent(12).unwrap()
let token = parent.to_token()
let neighbors = parent.edge_neighbors()
```

For a rectangle crossing the date line, the western longitude exceeds the
eastern longitude. Coverings are conservative candidates:

```moonbit
let rect = @s2geo.LatLngRect::from_degrees(-22.0, 170.0, -10.0, -170.0).unwrap()
let opts = @s2geo.CoverOptions::new(0, 10, 1, 12).unwrap()
let coverer = @s2geo.RegionCoverer::new(opts, @s2geo.CoverageBudget::default())
let cells = coverer.cover_rect(rect).unwrap().cell_ids()
```

For a radius search, construct a unit `Point3` for the center and use
`Cap::from_center_angle(center, Angle::from_nonnegative_radians(radius_m /
6371010.0).unwrap())`, then call `coverer.cover_cap(cap)`. Use the covering
cell ranges to find candidate points and apply your exact spherical distance
predicate to each candidate, including the boundary. A complete working
example is in the map bridge below.

## Offline interactive map

With MoonBit, Go, Node.js and Python 3 installed, run from the checkout root:

```sh
bash scripts/build-map-demo.sh
node examples/map-demo/smoke.mjs
python3 -m http.server 8000 --bind 127.0.0.1
```

Open `http://127.0.0.1:8000/examples/map-demo/`. The build produces local MoonBit JS and Go S2 Wasm artifacts in the ignored `_build/map-demo/` directory. The demo uses the actual
MoonBit JS bridge under ignored `_build/`; the smoke test loads that same
module. Click the schematic world map to inspect a leaf, parent and edge
neighbors; change the level or covering settings; choose **Viewport** and its
Fiji preset for a date-line crossing; or select **Radius** to see candidate
and exact-hit synthetic points. Use the local file control to explicitly load a
JSONL file with `id`, `name`, `category`, `subtype`, `lat` and `lon` on each
line. The file stays in the browser; attribution and the dataset fingerprint
are displayed after loading. Use the wheel or +/− buttons to zoom, drag to pan,
and Reset / Fit to return to the world or the loaded Xiamen view. Radius search compares independently built MoonBit and Go sorted CellId indexes, the fixed 0–20 / eight-cell covering,
and an exact spherical distance filter. No external tiles, CDN, or uploads are
used. The two rows show single-query results; click **Run benchmark** for an optional warmup and six alternating batches of 200 parsed queries per engine, without drawing. Results are measured on your device and are invalidated when inputs change. The Go Wasm measurement includes the JS/Wasm boundary and runtime overhead, so the two browser environments differ. Stop the server with Ctrl-C.

The default smoke test uses only synthetic points. To also check the optional
external M8 data and truth, set `S2GEO_M8_POI_JSONL`, `S2GEO_M8_QUERY_SET`, and
`S2GEO_M8_TRUTH` to the corresponding local files before running the smoke test.

## What it does

- Checked latitude/longitude and CellId construction, tokens, parents, neighbors and cell vertices.
- Spherical caps and rectangles; normalized cell unions with set operations.
- Bounded outer coverings with explicit level constraints and work budgets. `max_cells` is a quality target: a minimum level can require more cells. Rectangle tests are conservative and can admit false positives; filter candidates precisely.

**Non-goals:** polygons, general spatial indexes, interior coverings, a complete S2 API, and exhaustive formal proof of spherical geometry. Union operations do not have a unified total-work budget. Boundary choices reproduce the locked Go reference's floating-point evaluation on the measured platform; other platforms may differ.

## Evidence and measurements

The [CI workflow](.github/workflows/ci.yml) configures nine jobs: one hygiene-and-api job, five Verify jobs (Linux native, JS and Wasm-GC; macOS native and Wasm-GC), one diff-and-fuzz-go job, one benchmark job, and one package-gate job.

The differential gate compares against the pinned Go reference. For L1, it identifies reference-unstable inputs by asking the oracle for neighboring latitude/longitude values at ±1 ULP. Stable cases and the encoding opcodes are checked exactly; unstable leaf IDs must match the reference cell or a level-30 neighbor, and leaf-derived opcodes are skipped for those cases. The count depends on the oracle platform and is reported by the gate. Reproduce it with `python3 -B scripts/diff_gate.py --tier L1 --seed 20261212 --targets native,js,wasm-gc`.

[The differential report](docs/differential-report.md) describes L1/L2/L3 comparisons and coverage limits; [verification evidence](docs/verification-evidence.md) records observed defects and fixes. [Local benchmarks](docs/benchmarks.md) include release microbenchmarks, three scenarios, same-machine Go comparisons and JS/Wasm-GC sizes. These are measurements for specified inputs, not a universal performance claim. Run `bash scripts/run-benchmarks.sh` with the required toolchain on `PATH` to reproduce them. The [real POI benchmark](docs/real-poi-benchmark.md) uses external ODbL data and explains the separately supplied inputs.

### Native release performance (specific workload)

On the same machine, the M10 five-round median for 4,868 Xiamen POIs, 30 queries and `max_cells=8` was **23,101 QPS for MoonBit** versus **35,060 QPS for Go S2**, with a brute-force scan at **7,792 QPS**. Peak RSS was 3.88 MiB and 10.27 MiB respectively for MoonBit and Go. The older MoonBit baseline before optimization (`33288fb`) was 9,638 QPS; the current measurement is 2.40× that baseline. These native release measurements are distinct from the browser's MoonBit JS versus Go S2 Wasm comparison. For the current browser and device, build and open the offline map above and run its optional benchmark; the button measures the current single query.

### Browser comparison (fixed 30-query workload)

On Apple M5, Chromium headless 159.0.8154.6 and source commit `350d3ae`, an independent run used 4,868 externally supplied Xiamen POIs (© OpenStreetMap contributors, ODbL 1.0; not distributed here) and 10 centers × 3 radii. Both engines matched the reference ID hashes for all 30 queries. After 2 × 90 warmup calls per engine, six alternating rounds of 900 calls per engine measured the median batch mean [min–max]: **MoonBit JS 163.2 [162.7–169.8] µs/query**, **Go S2 Wasm 232.4 [227.1–242.8] µs/query**. Each measurement includes bridge calls, serialization, `JSON.parse` and reading the hit count, but excludes index construction and drawing. Go Wasm also includes the JS/Wasm boundary and runtime overhead. These are the two actual page paths, not an equal-payload kernel benchmark: MoonBit serializes full cell drawing fields (vertices, level, face, hex and token), while Go returns the token only. This fixed 30-query workload differs from the map button, which benchmarks the current single query; the native release results above have the opposite ordering.

## Choosing a grid

[S2](https://s2geometry.io/devguide/s2cell_hierarchy) projects six cube faces to the sphere and recursively divides each cell into four; its cell hierarchy and range operations suit hierarchical candidate filtering. [H3](https://h3geo.org/docs/) uses mostly hexagonal cells plus pentagons, useful for hexagonal neighborhood and aggregation workflows; its parent/child relation is exact as an index but only approximate geometrically. [HEALPix](https://healpix.sourceforge.io/html/intro.htm) offers equal-area, iso-latitude pixels and is designed for spherical data and harmonic analysis. Choose by geometry, interoperability and workload; this library implements neither H3 nor HEALPix.

## License and attribution

The project is licensed under [Apache-2.0](LICENSE). Adapted Go standard-library routines carry the [Go BSD-3-Clause license](LICENSE-GO); sources and Cephes attribution are in [THIRD_PARTY.md](THIRD_PARTY.md). This independent project is not affiliated with or endorsed by Google or the official S2 project. Apache-2.0 section 6 does not grant permission to use contributors' trade names, trademarks, service marks or product names except as stated there.
