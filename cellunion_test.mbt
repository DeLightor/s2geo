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
