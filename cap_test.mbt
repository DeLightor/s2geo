// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "cap constructors and spherical predicates" {
  let axis = @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()
  let opposite = @s2geo.Point3::new(-1.0, 0.0, 0.0).unwrap()
  let empty = @s2geo.Cap::empty()
  let full = @s2geo.Cap::full()
  let point = @s2geo.Cap::from_point(axis).unwrap()
  let hemisphere = @s2geo.Cap::from_center_height(axis, 1.0).unwrap()
  assert_true(empty.is_empty())
  assert_true(full.is_full())
  assert_true(full.is_valid())
  assert_eq(point.area(), 0.0)
  assert_true(point.contains_point(axis))
  assert_false(point.contains_point(opposite))
  assert_true(full.contains_cap(point))
  assert_true(point.contains_cap(empty))
  assert_false(empty.intersects_cap(full))
  assert_true(hemisphere.contains_point(axis))
  assert_false(hemisphere.contains_point(opposite))
  assert_true(@s2geo.Cap::from_center_height(axis, -1.0).unwrap().is_empty())
  assert_true(@s2geo.Cap::from_center_area(axis, 100.0).unwrap().is_full())
  assert_true(
    @s2geo.Cap::from_point(@s2geo.Point3::new(2.0, 0.0, 0.0).unwrap()) is Err(_),
  )
}

///|
test "cap and cell predicates include interior and closed edges" {
  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  let inside = @s2geo.Cap::from_point(
    @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap(),
  ).unwrap()
  let outside = @s2geo.Cap::from_point(
    @s2geo.Point3::new(-1.0, 0.0, 0.0).unwrap(),
  ).unwrap()
  assert_true(@s2geo.Cap::full().contains_cell(cell))
  assert_false(@s2geo.Cap::empty().may_intersect_cell(cell))
  assert_true(inside.may_intersect_cell(cell))
  assert_false(inside.contains_cell(cell))
  assert_false(outside.may_intersect_cell(cell))
}

///|
test "cap union handles disjoint and antipodal singleton caps" {
  let axis = @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()
  let other = @s2geo.Point3::new(0.0, 1.0, 0.0).unwrap()
  let opposite = @s2geo.Point3::new(-1.0, 0.0, 0.0).unwrap()
  let first = @s2geo.Cap::from_point(axis).unwrap()
  let second = @s2geo.Cap::from_point(other).unwrap()
  let combined = first.union(second)
  assert_true(
    (combined.radius() - 0.7853981633974483).abs() < 0.000000000000001,
  )
  assert_true(
    (combined.center().x() - combined.center().y()).abs() < 0.000000000000001,
  )
  let antipodal = first.union(@s2geo.Cap::from_point(opposite).unwrap())
  assert_true(
    (antipodal.radius() - 1.5707963267948966).abs() < 0.000000000000001,
  )
  assert_true(first.union(@s2geo.Cap::full()).is_full())
  assert_eq(first.union(@s2geo.Cap::empty()), first)
}

///|
test "cap and cell bounds include center and polar longitudes" {
  let north = @s2geo.Point3::new(0.0, 0.0, 1.0).unwrap()
  let cap = @s2geo.Cap::from_center_height(north, 0.5).unwrap()
  let rect = cap.rect_bound()
  assert_true(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(90.0, 170.0).unwrap()),
  )
  assert_false(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 0.0).unwrap()),
  )
  assert_true(@s2geo.Cap::empty().rect_bound().is_empty())
  assert_true(@s2geo.Cap::full().rect_bound().is_full())
  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  let bound = cell.cap_bound()
  assert_true(bound.contains_point(cell.center()))
  for vertex in cell.vertices() {
    assert_true(bound.contains_point(vertex))
  }
}

///|
test "m3 boundary probe" {
  let center = @s2geo.Point3::new(
    0x3fe10e66dc983965UL.reinterpret_as_double(),
    0x3fe94d1e3c94b217UL.reinterpret_as_double(),
    0xbfd347b9131f70f1UL.reinterpret_as_double(),
  ).unwrap()
  let p = @s2geo.Point3::new(
    0x3fe58a0bfcf28f4aUL.reinterpret_as_double(),
    0x3fe58a0bfcf28f4aUL.reinterpret_as_double(),
    0xbfd39bbc98b9e76fUL.reinterpret_as_double(),
  ).unwrap()
  let cap = @s2geo.Cap::from_center_height(
    center,
    0x3f91236bfd32bdf9UL.reinterpret_as_double(),
  ).unwrap()
  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  assert_true(cell.contains_point(p))
  assert_true(cap.contains_point(p))
  assert_true(cap.may_intersect_cell(cell))
}

///|
test "cap cell tangency with accepted nearly unit center" {
  let scale = 0.99999999999998
  let center = @s2geo.Point3::new(
    0.1 * scale,
    (1.0 - 0.1 * 0.1).sqrt() * scale,
    0.0,
  ).unwrap()
  let p = @s2geo.Point3::new(0.5.sqrt(), 0.5.sqrt(), 0.0).unwrap()
  let dx = center.x() - p.x()
  let dy = center.y() - p.y()
  let cap = @s2geo.Cap::from_center_height(center, (dx * dx + dy * dy) / 2.0).unwrap()
  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  assert_true(cell.contains_point(p))
  assert_true(cap.contains_point(p))
  assert_true(cap.may_intersect_cell(cell))
}

///|
test "caps touching low-level cell vertices do not miss intersection" {
  let axes = [
    @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap(),
    @s2geo.Point3::new(0.0, 0.0, 1.0).unwrap(),
    @s2geo.Point3::new(1.0 / 3.0.sqrt(), 1.0 / 3.0.sqrt(), 1.0 / 3.0.sqrt()).unwrap(),
  ]
  for face in 0..<6 {
    for
      id in @s2geo.CellId::from_face(face).unwrap().descendants(3, 64).unwrap() {
      let cell = @s2geo.Cell::from_cell_id(id)
      for point in cell.vertices() {
        for axis in axes {
          let dx = axis.x() - point.x()
          let dy = axis.y() - point.y()
          let dz = axis.z() - point.z()
          let cap = @s2geo.Cap::from_center_height(
            axis,
            (dx * dx + dy * dy + dz * dz) / 2.0,
          ).unwrap()
          assert_true(cap.contains_point(point))
          assert_true(cap.may_intersect_cell(cell))
        }
      }
    }
  }
}
