// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "two-bit Hilbert traversal matches one-bit traversal" {
  for face in 0..<6 {
    for k in 0..<10000 {
      let i = (k * 104729) & 1073741823
      let j = (k * 65537) & 1073741823
      assert_eq(hilbert_fast(face, i, j), hilbert_reference(face, i, j))
    }
  }
}

///|
fn hilbert_reference(face : Int32, i : Int32, j : Int32) -> UInt64 {
  let ij_to_pos = [[0, 1, 3, 2], [0, 3, 1, 2], [2, 3, 1, 0], [2, 1, 3, 0]]
  let orientation_delta = [1, 0, 0, 3]
  let mut orientation = face & 1
  let mut position = 0UL
  let mut bit = 29
  while bit >= 0 {
    let ij = (((i >> bit) & 1) << 1) | ((j >> bit) & 1)
    let pos = ij_to_pos[orientation][ij]
    position = (position << 2) | pos.to_uint64()
    orientation = orientation ^ orientation_delta[pos]
    bit = bit - 1
  }
  (face.to_uint64() << 61) | (position << 1) | 1UL
}
