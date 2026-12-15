// Copyright 2026 The s2geo Authors.
// Derived from github.com/golang/geo/s2/cellid.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.

///|
// Packed entries map orientation and two IJ bits to four position bits and
// the next orientation. Each entry occupies six bits.
fn hilbert_fast(face : Int32, i : Int32, j : Int32) -> UInt64 {
  let mut orientation = face & 1
  let mut position = 0UL
  let mut bit = 28
  while bit >= 0 {
    let key = (orientation << 4) | (((i >> bit) & 3) << 2) | ((j >> bit) & 3)
    let packed = match key >> 3 {
      0 => 0x61f245511380UL
      1 => 0xa2fcbc921dfbUL
      2 => 0xcf620ff7a101UL
      3 => 0xa65655ba0790UL
      4 => 0xe758e6fb0b6aUL
      5 => 0x8c4d61cb75aUL
      6 => 0x49c8ac5db9ebUL
      _ => 0xc6e3f34ad31UL
    }
    let entry = ((packed >> ((key & 7) * 6)) & 63UL).to_int()
    position = (position << 4) | (entry >> 2).to_uint64()
    orientation = entry & 3
    bit = bit - 2
  }
  (face.to_uint64() << 61) | (position << 1) | 1UL
}
