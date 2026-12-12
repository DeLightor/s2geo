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
