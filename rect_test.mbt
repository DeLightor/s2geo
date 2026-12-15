// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "rectangle degree bounds preserve dateline, full longitude and validation" {
  assert_true(
    @s2geo.LatLngRect::from_degrees(-20.0, 170.0, 20.0, -170.0) is Ok(_),
  )
  let rect = @s2geo.LatLngRect::from_degrees(-20.0, 170.0, 20.0, -170.0).unwrap()
  assert_true(rect.is_valid())
  assert_true(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 179.0).unwrap()),
  )
  assert_true(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, -179.0).unwrap()),
  )
  assert_false(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 0.0).unwrap()),
  )
  let full = @s2geo.LatLngRect::from_degrees(-90.0, -180.0, 90.0, 180.0).unwrap()
  assert_true(full.is_full())
  let meridian = @s2geo.LatLngRect::from_degrees(0.0, 180.0, 0.0, -180.0).unwrap()
  assert_true(
    meridian.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 180.0).unwrap()),
  )
  assert_true(@s2geo.LatLngRect::from_degrees(20.0, 0.0, -20.0, 1.0) is Err(_))
  assert_true(@s2geo.LatLngRect::from_degrees(-91.0, 0.0, 0.0, 1.0) is Err(_))
  assert_true(@s2geo.LatLngRect::from_degrees(0.0, -181.0, 1.0, 1.0) is Err(_))
  assert_true(
    @s2geo.LatLngRect::from_degrees(
      0.0,
      0.0,
      1.0,
      0x7ff0000000000000UL.reinterpret_as_double(),
    )
    is Err(_),
  )
}

///|
test "rectangle crosses date line and contains appropriate points" {
  let center = @s2geo.LatLng::from_degrees(0.0, 170.0).unwrap()
  let rect = @s2geo.LatLngRect::from_center_size(
    center,
    @s2geo.Angle::from_degrees(20.0).unwrap(),
    @s2geo.Angle::from_degrees(60.0).unwrap(),
  )
  assert_true(rect.is_valid())
  assert_true(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 179.0).unwrap()),
  )
  assert_true(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, -179.0).unwrap()),
  )
  assert_false(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 0.0).unwrap()),
  )
  assert_false(
    rect.contains_latlng(@s2geo.LatLng::from_degrees(11.0, 179.0).unwrap()),
  )
  assert_true(@s2geo.LatLngRect::full().contains_rect(rect))
  assert_false(@s2geo.LatLngRect::empty().intersects_rect(rect))
  let point = @s2geo.LatLngRect::from_latlng(center)
  assert_true(point.is_point())
  assert_true(rect.contains_rect(point))
  assert_eq(rect.intersection(@s2geo.LatLngRect::full()), rect)
  assert_eq(rect.union(@s2geo.LatLngRect::empty()), rect)
}

///|
test "rectangle area and spherical point containment" {
  let full = @s2geo.LatLngRect::full()
  assert_true((full.area() - 12.566370614359172).abs() < 0.00000000000001)
  assert_eq(@s2geo.LatLngRect::empty().area(), 0.0)
  let center = @s2geo.LatLng::from_degrees(0.0, 170.0).unwrap()
  let rect = @s2geo.LatLngRect::from_center_size(
    center,
    @s2geo.Angle::from_degrees(20.0).unwrap(),
    @s2geo.Angle::from_degrees(60.0).unwrap(),
  )
  assert_true((rect.center().lng_degrees() - 170.0).abs() < 0.00000000001)
  assert_true((rect.size().lng_degrees() - 60.0).abs() < 0.00000000001)
  assert_true(rect.contains_point(@s2geo.Point3::new(-1.0, 0.0, 0.0).unwrap()))
  assert_false(rect.contains_point(@s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()))
}

///|
test "rectangle bounds contain point and cover face cell" {
  let full = @s2geo.LatLngRect::full()
  let cell = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  assert_true(full.contains_cell(cell))
  assert_true(full.cap_bound().is_full())
  assert_true(@s2geo.LatLngRect::empty().cap_bound().is_empty())
  let point = @s2geo.LatLngRect::from_latlng(
    @s2geo.LatLng::from_degrees(0.0, 0.0).unwrap(),
  )
  assert_true(
    point.cap_bound().contains_point(@s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()),
  )
  assert_false(point.contains_cell(cell))
}

///|
test "rectangle cell intersection retains edges poles and the date line" {
  let equator = @s2geo.LatLngRect::from_latlng(
    @s2geo.LatLng::from_degrees(0.0, 45.0).unwrap(),
  )
  let face0 = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(0).unwrap())
  let face1 = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(1).unwrap())
  assert_true(equator.may_intersect_cell(face0))
  assert_true(equator.may_intersect_cell(face1))
  let date_line = @s2geo.LatLngRect::from_latlng(
    @s2geo.LatLng::from_degrees(0.0, -180.0).unwrap(),
  )
  let face3 = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(3).unwrap())
  assert_true(date_line.may_intersect_cell(face3))
  let north = @s2geo.LatLngRect::from_latlng(
    @s2geo.LatLng::from_degrees(90.0, 180.0).unwrap(),
  )
  let face2 = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(2).unwrap())
  assert_true(north.may_intersect_cell(face2))
  assert_false(@s2geo.LatLngRect::empty().may_intersect_cell(face0))
  assert_false(date_line.may_intersect_cell(face0))
}
