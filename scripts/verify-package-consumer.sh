#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
# Verify the exact release archive and exercise it from an independent module.
set -euo pipefail
if [[ -n "${MOONBIT_COMP_ROOT:-}" && -f "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh" ]]; then
  source "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh"
fi
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/m6-package-consumer.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$root"
moon package --list --target-dir "$work/target" --frozen 2>&1 | tee "$work/list.txt"
python3 -B - "$work" <<'PY'
from pathlib import Path
import sys, zipfile
work = Path(sys.argv[1])
required = set('''LICENSE LICENSE-GO THIRD_PARTY.md README.md docs/differential-report.md docs/verification-evidence.md docs/benchmarks.md docs/real-poi-benchmark.md docs/assets/s1-dateline-covering.svg docs/assets/s2-cap-radius-covering.svg moon.mod moon.pkg pkg.generated.mbti cap.mbt cell.mbt cellid.mbt cellunion.mbt coverer.mbt geometry.mbt go_fma.mbt go_trig.mbt hilbert_fast.mbt neighbors.mbt primitives.mbt rect.mbt cap_test.mbt cell_test.mbt cellid_test.mbt cellunion_test.mbt coverer_test.mbt geometry_test.mbt go_fma_wbtest.mbt go_trig_wbtest.mbt hilbert_fast_wbtest.mbt neighbors_test.mbt primitives_test.mbt rect_test.mbt'''.split())
archives = list((work / 'target/publish').glob('*.zip'))
if len(archives) != 1:
    raise SystemExit(f'expected one archive, found {archives}')
with zipfile.ZipFile(archives[0]) as archive:
    names = archive.namelist()
    if len(names) != 37 or len(set(names)) != 37 or set(names) != required:
        raise SystemExit(f'archive mismatch: missing={required-set(names)}, unexpected={set(names)-required}')
    listed = set((work / 'list.txt').read_text().splitlines())
    if not required <= listed:
        raise SystemExit(f'package list missing: {required-listed}')
    archive.extractall(work / 'published')
archives[0].unlink()
print('PASS: G6 exact 37-file allowlist; no other entries')
PY
mkdir -p "$work/consumer"
cat > "$work/moon.work" <<'EOF'
members = ["consumer", "published"]
EOF
cat > "$work/consumer/moon.mod" <<'EOF'
name = "local/consumer"
import {
  "DeLightor/s2geo@0.1.0",
}
EOF
cat > "$work/consumer/moon.pkg" <<'EOF'
import {
  "DeLightor/s2geo",
} for "test"
EOF
cat > "$work/consumer/consumer_test.mbt" <<'EOF'
///|
test "published geometry consumer" {
  let ll = @s2geo.LatLng::from_degrees(31.23, 121.47).unwrap()
  let id = @s2geo.CellId::from_lat_lng(ll)
  let cell = @s2geo.Cell::from_cell_id(id)
  assert_true(cell.contains_point(id.to_point()))
  let cap = @s2geo.Cap::from_point(id.to_point()).unwrap()
  assert_true(cap.contains_point(id.to_point()))
  let angle = @s2geo.Angle::from_degrees(2.0).unwrap()
  let rect = @s2geo.LatLngRect::from_center_size(ll, angle, angle)
  assert_true(rect.contains_latlng(ll))
  let cells = @s2geo.NormalizedCellUnion::from_cell_ids([id])
  assert_true(cells.contains_cell_id(id))
  let options = @s2geo.CoverOptions::new(0, 8, 1, 8).unwrap()
  let coverer = @s2geo.RegionCoverer::new(options, @s2geo.CoverageBudget::default())
  let cover = coverer.cover_rect(rect).unwrap()
  assert_true(cover.normalized().contains_cell_id(id))
}
EOF
cd "$work/consumer"
for target in native js wasm-gc; do
  moon check --deny-warn --target "$target"
  moon test --target "$target"
done
printf '%s\n' 'PASS: G7 isolated consumer on native, js and wasm-gc'
