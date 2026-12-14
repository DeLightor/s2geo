# s2geo

[![CI](https://github.com/DeLightor/s2geo/actions/workflows/ci.yml/badge.svg)](https://github.com/DeLightor/s2geo/actions/workflows/ci.yml)

Pure MoonBit spherical cell indexing and bounded region coverings, based on the S2 cell hierarchy and checked against a pinned Go S2 reference. It supports native, JavaScript and Wasm-GC targets.

![Cross-dateline viewport and its covering cells](docs/assets/s1-dateline-covering.svg)
![A spherical radius query at a cube-face edge](docs/assets/s2-cap-radius-covering.svg)

These static diagrams come from actual `s2geo` covering cell vertices; their renderer is `scripts/render-svg-assets.py`. The edges are shown as straight segments in an equirectangular projection. The date-line cells are split and closed at ±180°.

## Installation

The library is published on [mooncakes.io](https://mooncakes.io/docs/#/DeLightor/s2geo). Add it to an existing MoonBit module:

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

From a full source checkout with MoonBit, Python 3 and Go available, `bash scripts/matrix-verify.sh` runs the minimal example and all three scenario gates. The competition's locked toolchain requires sourcing its `ops/toolchain-env.sh` first. The examples and verification scripts are excluded from the published package.

## What it does

- Checked latitude/longitude and CellId construction, tokens, parents, neighbors and cell vertices.
- Spherical caps and rectangles; normalized cell unions with set operations.
- Bounded outer coverings with explicit level constraints and work budgets. `max_cells` is a quality target: a minimum level can require more cells. Rectangle tests are conservative and can admit false positives; filter candidates precisely.

**Non-goals:** polygons, general spatial indexes, interior coverings, a complete S2 API, and exhaustive formal proof of spherical geometry. Union operations do not have a unified total-work budget. Boundary choices reproduce the locked Go reference's floating-point evaluation on the measured platform; other platforms may differ.

## Evidence and measurements

Current test state ([CI](.github/workflows/ci.yml), run on every push): **9 jobs green** — hygiene/format/API snapshot/secret scan, the Go-oracle differential harness, six `Verify` jobs (native / js / wasm-gc × Linux and macOS), benchmark smoke, and the package-allowlist gate.

The differential gate is bit-exact against the pinned Go reference and **architecture-independent**: for each input it asks the reference for the leaf CellID at `lat/lng ± 1 ULP`, and where the reference flips its own answer inside a rounding step (the recorded cube-face-corner inputs, 59–63 of 1000 depending on architecture) the leaf is checked as membership of the reference cell or its level-30 neighbours; the other 917 points and the three encoding opcodes are asserted exactly. Measured 1000/1000 on both an arm64 and an amd64 oracle.

[The differential report](docs/differential-report.md) describes L1/L2/L3 comparisons and coverage limits; [verification evidence](docs/verification-evidence.md) records observed defects and fixes. [Local benchmarks](docs/benchmarks.md) include release microbenchmarks, three scenarios, same-machine Go comparisons and JS/Wasm-GC sizes. These are measurements for specified inputs, not a universal performance claim. Run `bash scripts/run-benchmarks.sh` after sourcing the toolchain to reproduce them.

## Choosing a grid

[S2](https://s2geometry.io/devguide/s2cell_hierarchy) projects six cube faces to the sphere and recursively divides each cell into four; its cell hierarchy and range operations suit hierarchical candidate filtering. [H3](https://h3geo.org/docs/) uses mostly hexagonal cells plus pentagons, useful for hexagonal neighborhood and aggregation workflows; its parent/child relation is exact as an index but only approximate geometrically. [HEALPix](https://healpix.sourceforge.io/html/intro.htm) offers equal-area, iso-latitude pixels and is designed for spherical data and harmonic analysis. Choose by geometry, interoperability and workload; this library implements neither H3 nor HEALPix.

## License and attribution

The project is licensed under [Apache-2.0](LICENSE). Adapted Go standard-library routines carry the [Go BSD-3-Clause license](LICENSE-GO); sources and Cephes attribution are in [THIRD_PARTY.md](THIRD_PARTY.md). This independent project is not affiliated with or endorsed by Google or the official S2 project. Apache-2.0 section 6 does not grant permission to use contributors' trade names, trademarks, service marks or product names except as stated there.
