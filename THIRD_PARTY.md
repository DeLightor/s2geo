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
- `cellid.mbt`, `geometry.mbt`, `hilbert_fast.mbt`, and `neighbors.mbt` adapt `s2/cellid.go`, `s2/stuv.go` and `s2/latlng.go`; they retain Google attribution and identify the MoonBit rewrite and input validation changes. `hilbert_fast.mbt` implements Hilbert encoding in pure MoonBit with a packed two-bit lookup table.
- `cellunion.mbt` adapts normalization and cell-set operations from `s2/cellunion.go`, rewritten in MoonBit as a separate normalized type with bounded expansion.
- `cell.mbt` adapts `s2/cell.go`, `s2/stuv.go`, `s2/point.go`, and `s2/point_measures.go`, Copyright 2014 and 2018 Google Inc., with checked vertex indices and shared UV bounds when computing all four vertices.
- `cap.mbt` adapts `s2/cap.go` and `s1/chordangle.go`, Copyright 2014 and 2015 Google Inc., with checked finite inputs and unit centers; cell predicates reuse cell UV bounds and local vertices.
- The cap/cell predicate deliberately adds a linear rounding margin: for a
  documented exact edge tangency the pinned Go `Cap.IntersectsCell` returns
  false while the MoonBit predicate conservatively returns true. The margin
  also accounts for the constructor's accepted near-unit center tolerance.
- `rect.mbt` adapts `s2/rect.go` and `s1/interval.go`, Copyright 2014 Google Inc., using checked angle and coordinate inputs, including explicit degree bounds.
- `coverer.mbt` implements a budgeted breadth-first outer covering independently;
  `s2/regioncoverer.go` is the pinned behavioral reference, not copied source.
- `tools/s2-oracle-go/` is a thin differential-testing harness that imports `github.com/golang/geo/s2` at the pinned commit via `go.mod`/`go.sum` without bundling upstream Go source code into this repository or into `mooncakes.io` packages.

## Trademark Notice (Apache-2.0 Section 6)

This repository is an independent community MoonBit library derived from the open-source S2 geometry project; it is not an official Google product.

## Go standard library trigonometry

The bounded trigonometry in go_trig.mbt and software fused multiply-add in
go_fma.mbt are adapted from math/sin.go, math/sincos.go, and math/fma.go in
Go 1.27.5, Copyright 2011, 2010, and 2019 The Go Authors, respectively, under
BSD-3-Clause. The complete
license is included in LICENSE-GO. The trigonometric approximation and
coefficients derive from the Cephes Math Library, Copyright 1984, 1987, 1989,
1992, 2000 Stephen L. Moshier; its readme permits free use without support or
guarantee. These routines are restricted to the checked latitude/longitude
range and rewritten for MoonBit, with explicit software fusion to match the
locked local Go arm64 reference's evaluation order across backends.

The following notice is reproduced from Go 1.27.5 `math/sin.go`:

```text
Cephes Math Library Release 2.8:  June, 2000
Copyright 1984, 1987, 1989, 1992, 2000 by Stephen L. Moshier

The readme file at http://netlib.sandia.gov/cephes/ says:
   Some software in this archive may be from the book _Methods and
Programs for Mathematical Functions_ (Prentice-Hall or Simon & Schuster
International, 1989) or from the Cephes Mathematical Library, a
commercial product. In either event, it is copyrighted by the author.
What you see here may be used freely but it comes with no support or
guarantee.

  The two known misprints in the book are repaired here in the
source listings for the gamma function and the incomplete beta
integral.

  Stephen L. Moshier
  moshier@na-net.ornl.gov
```

The Go 1.27.5 distribution also contains a `PATENTS` file granting additional
patent rights; it does not impose a redistribution obligation.

The angle and interval primitives in primitives.mbt adapt s1/angle.go,
s1/interval.go, and r1/interval.go from the pinned golang/geo baseline,
Copyright 2014 Google Inc., Apache-2.0, rewritten in MoonBit with checked inputs.

Test vectors are generated with the pinned Go oracle or derived manually;
generated differential test files are not committed or included in packages.
