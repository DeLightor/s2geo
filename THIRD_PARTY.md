# Third-Party Notices and Attribution

This project (`s2geo`) is an independent pure-MoonBit implementation and port of a scoped subset of S2 geometry (originating from Google's open-source S2 geometry project), using the Go port as its pinned upstream reference baseline.

## Upstream Reference Baseline

- **Repository**: `https://github.com/golang/geo`
- **Branch**: `master` (upstream has no Git tags as of lock date)
- **Pinned Commit SHA**: `060cd74ed0c3091d6976a8b79cdc9b7313294aa4`
- **Commit Timestamp (UTC)**: `2026-12-11T04:06:59Z`
- **Go Module Pseudo-Version**: `v0.0.0-20261211040659-060cd74ed0c3`
- **Upstream License**: Apache License, Version 2.0 (`Apache-2.0`)
- **Upstream `NOTICE` File**: None present in `golang/geo` at the pinned commit.

## Scope and Modification Statement

- Port scope: pure-MoonBit core covering 64-bit `CellId`, cube-face projection, `Cell`, `NormalizedCellUnion`, `ConstrainedCovering`, `Cap`, `LatLngRect`, and `RegionCoverer` (with explicit error handling and `CoverageBudget` resource limits).
- Explicit Non-Goals for initial scope: arbitrary `S2Polygon` boolean operations, `S2ShapeIndex`, `S2ClosestEdgeQuery`, WGS84 ellipsoidal geodesy, network/tile rendering.
- `cellid.mbt`, `geometry.mbt`, and `neighbors.mbt` adapt `s2/cellid.go`, `s2/stuv.go` and `s2/latlng.go`; they retain Google attribution and identify the MoonBit rewrite and input validation changes. The Hilbert traversal is implemented bit by bit instead of using the Go lookup tables.
- `tools/s2-oracle-go/` is a thin differential-testing harness that imports `github.com/golang/geo/s2` at the pinned commit via `go.mod`/`go.sum` without bundling upstream Go source code into this repository or into `mooncakes.io` packages.

## Trademark Notice (Apache-2.0 Section 6)

This repository is an independent community MoonBit library derived from the open-source S2 geometry project; it is not an official Google product.

## Go standard library trigonometry

The bounded trigonometry in go_trig.mbt and software fused multiply-add in
go_fma.mbt are adapted from math/sin.go and math/fma.go in Go 1.27.5,
Copyright 2011 and 2019 The Go Authors, under BSD-3-Clause. The complete
license is included in LICENSE-GO. The trigonometric approximation and
coefficients derive from the Cephes Math Library, Copyright 1984, 1987, 1989,
1992, 2000 Stephen L. Moshier; its readme permits free use without support or
guarantee. These routines are restricted to the checked latitude/longitude
range and rewritten for MoonBit, with explicit software fusion to match the
locked local Go arm64 reference's evaluation order across backends.

The angle and interval primitives in primitives.mbt adapt s1/angle.go,
s1/interval.go, and r1/interval.go from the pinned golang/geo baseline,
Copyright 2014 Google Inc., Apache-2.0, rewritten in MoonBit with checked inputs.
