// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "face and interior neighbors follow Go order across seams" {
  let face = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("valid face")
  }
  let edge = face.edge_neighbors()
  assert_eq(edge[0].raw(), 0xb000000000000000UL)
  assert_eq(edge[1].raw(), 0x3000000000000000UL)
  assert_eq(edge[2].raw(), 0x5000000000000000UL)
  assert_eq(edge[3].raw(), 0x9000000000000000UL)
  let all_face = match face.all_neighbors(0, 8) {
    Ok(ids) => ids
    Err(_) => abort("valid face neighbors")
  }
  let expected_face = [
    0xb000000000000000UL, 0xb000000000000000UL, 0xb000000000000000UL, 0x5000000000000000UL,
    0x9000000000000000UL, 0x3000000000000000UL, 0x5000000000000000UL, 0x5000000000000000UL,
  ]
  for k in 0..<8 {
    assert_eq(all_face[k].raw(), expected_face[k])
  }
  let city = match @s2geo.CellId::from_raw(0x8085809ec0000000UL) {
    Ok(id) => id
    Err(_) => abort("valid city cell")
  }
  let neighbors = match city.all_neighbors(15, 8) {
    Ok(ids) => ids
    Err(_) => abort("valid neighbors")
  }
  let expected = [
    0x80858098c0000000UL, 0x8085809fc0000000UL, 0x8085809f40000000UL, 0x8085809c40000000UL,
    0x8085809940000000UL, 0x8085809e40000000UL, 0x8085809bc0000000UL, 0x8085809dc0000000UL,
  ]
  assert_eq(neighbors.length(), 8)
  for k in 0..<8 {
    assert_eq(neighbors[k].raw(), expected[k])
  }
  assert_true(city.all_neighbors(14, 100) is Err(_))
  assert_true(city.all_neighbors(30, 100) is Err(_))
}
