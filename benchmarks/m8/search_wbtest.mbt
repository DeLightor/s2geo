// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "spherical distance and inclusive radius select synthetic points" {
  let center = Point::{ lat: 0.0, lon: 0.0, index: 0, }
  let p = Point::{ lat: 0.0, lon: 1.0, index: 1, }
  let d = distance(center, p)
  assert_true((d - 111195.10117748393).abs() < 0.000001)
  let matches = nearby([center, p], center, d)
  assert_eq(matches.length(), 2)
  assert_true(matches.contains(1))
  assert_eq(nearby([center, p], center, d - 0.01).length(), 1)
}

///|
test "indexed radius search agrees with brute force on synthetic boundaries" {
  let center = Point::{ lat: 0.0, lon: 0.0, index: 0, }
  let p = Point::{ lat: 0.0, lon: 0.01, index: 1, }
  let far = Point::{ lat: 0.0, lon: 30.0, index: 2, }
  let points = [center, p, far]
  let radius = distance(center, p)
  for max_cells in [8, 16] {
    let matches = nearby(
      candidates(build_index(points), center, radius, max_cells),
      center,
      radius,
    )
    assert_eq(matches.length(), 2)
    assert_true(matches.contains(0))
    assert_true(matches.contains(1))
    assert_false(matches.contains(2))
  }
}
