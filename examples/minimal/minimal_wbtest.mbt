// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "minimal sample covers its starting point" {
  let (id, rect, covering) = sample()
  assert_true(rect.contains_latlng(id.to_lat_lng()))
  assert_true(covering.normalized().contains_cell_id(id))
}
