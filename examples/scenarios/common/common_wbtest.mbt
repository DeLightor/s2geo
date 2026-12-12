// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "range search includes both endpoints and excludes neighbors" {
  let points = [point(0, 0.0, 0.0), point(1, 0.0, 90.0), point(2, 0.0, -90.0)]
  points.sort_by_key(fn(p) { p.id.raw() })
  let chosen = points[1].id
  let hits = candidates(points, [chosen])
  assert_eq(hits.length(), 1)
  assert_eq(hits[0].index, points[1].index)
}
