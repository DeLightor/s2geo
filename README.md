# s2geo

A pure-MoonBit implementation of the S2 cell identifier and spherical
coordinate foundations, using the Go S2 port at commit
`060cd74ed0c3091d6976a8b79cdc9b7313294aa4` as the reference.

The current scope includes checked CellId and coordinate primitives, Cell
geometry, normalized cell unions, spherical caps and latitude/longitude
rectangles, and bounded outer coverings. It does not implement polygons,
spatial indexes, interior coverings, or the full S2 API.

The module name `delightor/s2geo` is a local placeholder. Confirm the final
registered namespace before publishing.

## Use

Constructors reject invalid inputs with `S2Error`. CellId values can only be
created through checked APIs; `all_neighbors` and `descendants` require an
explicit output budget.

`RegionCoverer` produces a `ConstrainedCovering` whose levels obey the chosen
minimum, maximum, and level modulus; its normalized cell union is a separate
type. `max_cells` is a soft quality target, while `CoverageBudget` bounds
candidate work, output, and steps and returns `ResourceLimit` on exhaustion.
`NormalizedCellUnion::to_constrained` converts an existing union under the same
level rules and budget, coarsening cells when necessary to preserve coverage.
Rectangle/cell intersection uses conservative bounding rectangles, so it can
return false positives.

```moonbit
let location = match @s2geo.LatLng::from_degrees(37.7749, -122.4194) {
  Ok(value) => value
  Err(_) => abort("invalid location")
}
let leaf = @s2geo.CellId::from_lat_lng(location)
let cell = match leaf.parent(12) {
  Ok(value) => value
  Err(_) => abort("invalid level")
}
println(cell.to_token())
```

Longitude inputs must be in [-180, 180] and latitude in [-90, 90]. Both
endpoints of longitude are accepted; at exact S2 cell boundaries their cell
selection follows the locked Go reference's floating-point calculation.
The deterministic trigonometry reproduces the evaluation order of the local
Go 1.27.5 arm64 reference, including fused multiply-add. Other Go builds may
make different floating-point choices at boundaries, so validate against the
intended reference and platform.

## Verify locally

```bash
moon fmt --check
moon info
moon check --deny-warn --target native
moon build --target native
moon test --target native
moon check --deny-warn --target js
moon build --target js
moon test --target js
moon check --deny-warn --target wasm-gc
moon build --target wasm-gc
moon test --target wasm-gc
(cd tools/s2-oracle-go && go mod verify && go test -v ./...)
python3 scripts/diff_gate.py --tier L1 --seed 20261212 --targets native,js,wasm-gc
python3 scripts/diff_gate.py --tier L2 --seed 20261212 --targets native,js,wasm-gc
python3 scripts/diff_gate.py --tier L3 --seed 20261212 --targets native,js,wasm-gc
```

The L1 gate checks the actual locked Go revision, oracle and backend result
counts, strict integer and boolean results, explicit floating-point tolerances,
and its own failure paths. L2 compares geometry, and L3 checks covering
structure and independently sampled coverage against the pinned reference.
Sampling is not an exhaustive proof over the sphere. The gates generate
temporary test fixtures and remove them on exit. Go tools and the gate are
excluded from the MoonBit package.

## Attribution

The project is licensed under Apache-2.0; adapted Go standard-library routines
are under BSD-3-Clause. See [LICENSE](LICENSE), [LICENSE-GO](LICENSE-GO) and
[THIRD_PARTY.md](THIRD_PARTY.md) for sources, modifications, notices and license
terms. This independent community project is not an official Google product.
