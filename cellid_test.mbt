// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "face cells and hierarchy retain S2 bit layout" {
  let face = match @s2geo.CellId::from_face(5) {
    Ok(id) => id
    Err(_) => abort("valid face rejected")
  }
  assert_eq(face.raw(), 0xb000000000000000UL)
  assert_eq(face.face(), 5)
  assert_eq(face.level(), 0)
  let children = match face.children() {
    Ok(ids) => ids
    Err(_) => abort("face should have children")
  }
  assert_eq(children[0].raw(), 0xa400000000000000UL)
  assert_eq(children[3].raw(), 0xbc00000000000000UL)
  assert_eq(children[2].parent(0), Ok(face))
  assert_true(face.contains(children[2]))
  assert_false(children[0].intersects(children[1]))
  assert_eq(face.range_min(), 0xa000000000000001UL)
  assert_eq(face.range_max(), 0xbfffffffffffffffUL)
}

///|
test "invalid cells and hierarchy levels are rejected" {
  assert_true(@s2geo.CellId::from_raw(0UL) is Err(_))
  assert_true(@s2geo.CellId::from_raw(0xc000000000000001UL) is Err(_))
  assert_true(@s2geo.CellId::from_raw(2UL) is Err(_))
  assert_true(@s2geo.CellId::from_face(6) is Err(_))
  let leaf = match @s2geo.CellId::from_raw(1UL) {
    Ok(id) => id
    Err(_) => abort("valid leaf rejected")
  }
  assert_eq(leaf.level(), 30)
  assert_true(leaf.children() is Err(_))
  assert_true(leaf.parent(31) is Err(_))
}

///|
test "tokens preserve leading zeroes and reject malformed ids" {
  let id = match @s2geo.CellId::from_token("0000000000000001") {
    Ok(id) => id
    Err(_) => abort("valid leaf token rejected")
  }
  assert_eq(id.raw(), 1UL)
  assert_eq(id.to_token(), "0000000000000001")
  let root = match @s2geo.CellId::from_token("b") {
    Ok(id) => id
    Err(_) => abort("valid face token rejected")
  }
  assert_eq(root.to_token(), "b")
  assert_true(@s2geo.CellId::from_token("") is Err(_))
  assert_true(@s2geo.CellId::from_token("X") is Err(_))
  assert_true(@s2geo.CellId::from_token("1_0") is Err(_))
  assert_true(@s2geo.CellId::from_token("10000000000000000") is Err(_))
}

///|
test "face position constructor and adjacent traversal validate boundaries" {
  let id = match @s2geo.CellId::from_face_pos_level(5, 0UL, 1) {
    Ok(id) => id
    Err(_) => abort("valid face position rejected")
  }
  assert_eq(id.raw(), 0xa400000000000000UL)
  assert_eq(id.next().map(fn(next) { next.raw() }), Ok(0xac00000000000000UL))
  assert_eq(id.prev().map(fn(prev) { prev.raw() }), Ok(0x9c00000000000000UL))
  assert_true(@s2geo.CellId::from_face_pos_level(6, 0UL, 0) is Err(_))
  assert_true(@s2geo.CellId::from_face_pos_level(0, 0UL, 31) is Err(_))
  assert_true(
    @s2geo.CellId::from_face_pos_level(0, 0x2000000000000000UL, 0) is Err(_),
  )
  let first = match @s2geo.CellId::from_raw(1UL) {
    Ok(id) => id
    Err(_) => abort("valid leaf rejected")
  }
  assert_true(first.prev() is Err(_))
}

///|
test "bounded descendants preserve Hilbert order and reject invalid requests" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  assert_true(face.is_face())
  assert_false(face.is_leaf())
  assert_eq(face.position(), 0x1000000000000000UL)
  let child = match face.child(2) {
    Ok(id) => id
    Err(_) => abort("child rejected")
  }
  assert_eq(child.raw(), 0x1400000000000000UL)
  assert_true(face.child(4) is Err(_))
  let ids = match face.descendants(2, 16) {
    Ok(ids) => ids
    Err(_) => abort("descendants rejected")
  }
  assert_eq(ids.length(), 16)
  assert_eq(ids[0].raw(), 0x0100000000000000UL)
  assert_eq(ids[15].raw(), 0x1f00000000000000UL)
  assert_true(face.descendants(2, 15) is Err(_))
  assert_true(face.descendants(30, 1000) is Err(_))
  assert_true(child.descendants(0, 100) is Err(_))
}
