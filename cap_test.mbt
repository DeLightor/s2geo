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
