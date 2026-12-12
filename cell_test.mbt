// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "face cell vertices and closed boundary containment" {
  let id = match @s2geo.CellId::from_face(0) {
    Ok(value) => value
    Err(_) => abort("face")
  }
  let cell = @s2geo.Cell::from_cell_id(id)
  assert_eq(cell.id(), id)
  assert_eq(cell.face(), 0)
  assert_eq(cell.level(), 0)
  assert_eq(cell.orientation(), 0)
  assert_false(cell.is_leaf())
  assert_true(cell.vertex(-1) is Err(_))
  assert_true(cell.vertex(4) is Err(_))
  let vertices = cell.vertices()
  assert_eq(vertices.length(), 4)
  assert_true((vertices[0].x() - 0.5773502691896258).abs() < 0.000000000000001)
  assert_true((vertices[0].y() + 0.5773502691896258).abs() < 0.000000000000001)
  assert_true((vertices[0].z() + 0.5773502691896258).abs() < 0.000000000000001)
  let seam = match @s2geo.Point3::new(1.0, 1.0, 0.0) {
    Ok(value) => value
    Err(_) => abort("point")
  }
  let adjacent = match @s2geo.CellId::from_face(1) {
    Ok(value) => @s2geo.Cell::from_cell_id(value)
    Err(_) => abort("face")
  }
  assert_true(cell.contains_point(seam))
  assert_true(adjacent.contains_point(seam))
  assert_false(cell.may_intersect(adjacent))
  assert_false(cell.contains_cell(adjacent))
}

///|
test "cell areas at face and leaf levels" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(value) => @s2geo.Cell::from_cell_id(value)
    Err(_) => abort("face")
  }
  assert_true((face.exact_area() - 2.0943951023931953).abs() < 0.00000000000001)
  assert_eq(face.approx_area(), face.average_area())
  let leaf = match @s2geo.CellId::from_raw(1UL) {
    Ok(value) => @s2geo.Cell::from_cell_id(value)
    Err(_) => abort("leaf")
  }
  assert_true(leaf.is_leaf())
  assert_true(leaf.exact_area() > 0.0)
  assert_true(leaf.approx_area() > 0.0)
  assert_true(leaf.average_area() > 0.0)
}

///|
test "cell latitude longitude bounds handle poles and the date line" {
  let polar = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(2).unwrap()).rect_bound()
  assert_true(
    polar.contains_latlng(@s2geo.LatLng::from_degrees(90.0, -120.0).unwrap()),
  )
  assert_true(
    polar.contains_latlng(@s2geo.LatLng::from_degrees(45.0, 120.0).unwrap()),
  )
  assert_false(
    polar.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 0.0).unwrap()),
  )
  let dateline = @s2geo.Cell::from_cell_id(@s2geo.CellId::from_face(3).unwrap()).rect_bound()
  assert_true(
    dateline.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 180.0).unwrap()),
  )
  assert_true(
    dateline.contains_latlng(@s2geo.LatLng::from_degrees(0.0, -180.0).unwrap()),
  )
  assert_false(
    dateline.contains_latlng(@s2geo.LatLng::from_degrees(0.0, 0.0).unwrap()),
  )
}
