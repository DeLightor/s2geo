// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "cell union normalizes recursively and isolates its cell list" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let children = match face.children() {
    Ok(ids) => ids
    Err(_) => abort("children rejected")
  }
  let grandchildren = match children[0].children() {
    Ok(ids) => ids
    Err(_) => abort("grandchildren rejected")
  }
  let input = [
    children[3],
    children[2],
    grandchildren[3],
    grandchildren[0],
    grandchildren[1],
    children[1],
    grandchildren[2],
    grandchildren[2],
  ]
  let union = @s2geo.NormalizedCellUnion::from_cell_ids(input)
  assert_eq(union.cell_ids(), [face])
  input[0] = face
  let output = union.cell_ids()
  output[0] = children[0]
  assert_eq(union.cell_ids(), [face])
  assert_true(union.contains_cell_id(children[0]))
  assert_true(union.intersects_cell_id(children[3]))
  assert_eq(union.len(), 1)
  assert_false(union.is_empty())
}

///|
test "cell union set operations respect hierarchy" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let other = match @s2geo.CellId::from_face(1) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let children = match face.children() {
    Ok(ids) => ids
    Err(_) => abort("children rejected")
  }
  let root = @s2geo.NormalizedCellUnion::from_cell_ids([face])
  let part = @s2geo.NormalizedCellUnion::from_cell_ids([children[1], other])
  let empty = @s2geo.NormalizedCellUnion::from_cell_ids([])
  assert_true(root.contains_union(empty))
  assert_false(root.contains_union(part))
  assert_true(root.intersects_union(part))
  assert_false(root.intersects_union(empty))
  assert_eq(root.union(part).cell_ids(), [face, other])
  assert_eq(root.intersection(part).cell_ids(), [children[1]])
  assert_eq(root.difference(part).cell_ids(), [
    children[0],
    children[2],
    children[3],
  ])
  assert_true(root.difference(root).is_empty())
  assert_eq(root.difference(empty).cell_ids(), [face])
}

///|
test "denormalization preserves levels and enforces resource bounds" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let root = @s2geo.NormalizedCellUnion::from_cell_ids([face])
  let expanded = match root.denormalize(2, 2) {
    Ok(ids) => ids
    Err(_) => abort("denormalize rejected")
  }
  assert_eq(expanded.length(), 16)
  for id in expanded {
    assert_eq(id.level(), 2)
    assert_true(face.contains(id))
  }
  assert_true(root.denormalize(-1, 1) is Err(_))
  assert_true(root.denormalize(1, 0) is Err(_))
  assert_true(root.denormalize(1, 4) is Err(_))
  assert_true(root.denormalize(30, 1) is Err(_))
  assert_true(root.denormalize(9, 1) is Err(@s2geo.S2Error::ResourceLimit))
}

///|
test "cell union contains point by its leaf cell" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let point = match @s2geo.Point3::new(1.0, 0.0, 0.0) {
    Ok(value) => value
    Err(_) => abort("point rejected")
  }
  let region = @s2geo.NormalizedCellUnion::from_cell_ids([face])
  assert_true(region.contains_point(point))
  assert_false(
    @s2geo.NormalizedCellUnion::from_cell_ids([]).contains_point(point),
  )
}

///|
test "union areas sum the constituent cells" {
  let face0 = @s2geo.CellId::from_face(0).unwrap()
  let face1 = @s2geo.CellId::from_face(1).unwrap()
  let union = @s2geo.NormalizedCellUnion::from_cell_ids([face0, face1])
  assert_true(
    (union.exact_area() - 4.1887902047863905).abs() < 0.00000000000001,
  )
  assert_eq(
    union.approx_area(),
    @s2geo.Cell::from_cell_id(face0).approx_area() * 2.0,
  )
  assert_eq(
    union.average_area(),
    @s2geo.Cell::from_cell_id(face0).average_area() * 2.0,
  )
}

///|
test "union bounds cover constituent cells" {
  let face = @s2geo.CellId::from_face(0).unwrap()
  let union = @s2geo.NormalizedCellUnion::normalize([face])
  let cell = @s2geo.Cell::from_cell_id(face)
  assert_true(union.rect_bound().contains_cell(cell))
  assert_true(union.cap_bound().contains_cell(cell))
  let empty = @s2geo.NormalizedCellUnion::from_cell_ids([])
  assert_true(empty.rect_bound().is_empty())
  assert_true(empty.cap_bound().is_empty())
}

///|
test "union cap bound uses a stable weighted centroid" {
  let union = @s2geo.NormalizedCellUnion::from_cell_ids([
    @s2geo.CellId::from_raw(0x5400000000000000UL).unwrap(),
    @s2geo.CellId::from_raw(0x6fa31c0000000000UL).unwrap(),
    @s2geo.CellId::from_raw(0x94b2db80c6b00000UL).unwrap(),
    @s2geo.CellId::from_raw(0xb400000000000000UL).unwrap(),
  ])
  // The x sum has condition number about 2.4e4; upstream S2 describes
  // this weighted centroid as an approximate, not minimum-area, cap axis.
  let expected = -0.9847348291690361266
  let cap = union.cap_bound()
  let rect = union.rect_bound()
  assert_true((cap.center().x() - expected).abs() <= 0.000000000001)
  for id in union.cell_ids() {
    let cell = @s2geo.Cell::from_cell_id(id)
    assert_true(cap.contains_cell(cell))
    assert_true(cap.height() >= cell.cap_bound().height())
    assert_true(rect.contains_cell(cell))
  }
}
