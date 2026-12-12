// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn sample() -> (@s2geo.CellId, @s2geo.LatLngRect, @s2geo.ConstrainedCovering) {
  let ll = @s2geo.LatLng::from_degrees(31.23, 121.47).unwrap()
  let id = @s2geo.CellId::from_lat_lng(ll)
  let size = @s2geo.Angle::from_degrees(2.0).unwrap()
  let rect = @s2geo.LatLngRect::from_center_size(ll, size, size)
  let opts = @s2geo.CoverOptions::new(0, 8, 1, 8).unwrap()
  let coverer = @s2geo.RegionCoverer::new(
    opts,
    @s2geo.CoverageBudget::default(),
  )
  (id, rect, coverer.cover_rect(rect).unwrap())
}

///|
fn main {
  let (id, rect, covering) = sample()
  show_result(id, rect, covering)
}
