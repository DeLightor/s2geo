// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/cellid.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with checked constructors and hierarchy operations.

///|
/// Validation failures for the checked S2 API.
#derive(Eq, Debug)
pub enum S2Error {
  InvalidCellId
  InvalidFace
  InvalidLevel
  InvalidToken
  InvalidPosition
  InvalidIJ
  NonFinite
  LatitudeOutOfRange
  LongitudeOutOfRange
  ZeroVector
  ResourceLimit
  LeafHasNoChildren
}

///|
/// An S2 cell identifier. Values are created through checked constructors.
#derive(Eq, Debug)
pub struct CellId {
  bits : UInt64
}

///|
fn cell_lsb(bits : UInt64) -> UInt64 {
  bits & (bits.lnot() + 1UL)
}

///|
pub fn CellId::from_raw(bits : UInt64) -> Result[CellId, S2Error] {
  if bits >> 61 >= 6UL || (cell_lsb(bits) & 0x1555555555555555UL) == 0UL {
    Err(InvalidCellId)
  } else {
    Ok({ bits, })
  }
}

///|
pub fn CellId::from_face(face : Int32) -> Result[CellId, S2Error] {
  if face < 0 || face >= 6 {
    Err(InvalidFace)
  } else {
    Ok({ bits: (face.to_uint64() << 61) | (1UL << 60), })
  }
}

///|
pub fn CellId::raw(self : CellId) -> UInt64 {
  self.bits
}

///|
pub fn CellId::face(self : CellId) -> Int32 {
  (self.bits >> 61).to_int()
}

///|
pub fn CellId::level(self : CellId) -> Int32 {
  let mut bit = cell_lsb(self.bits)
  let mut level = 30
  while bit > 1UL {
    bit = bit >> 2
    level = level - 1
  }
  level
}

///|
pub fn CellId::parent(self : CellId, level : Int32) -> Result[CellId, S2Error] {
  if level < 0 || level > self.level() {
    return Err(InvalidLevel)
  }
  let lsb = 1UL << (2 * (30 - level))
  Ok({ bits: (self.bits & (lsb - 1UL).lnot()) | lsb, })
}

///|
pub fn CellId::children(self : CellId) -> Result[Array[CellId], S2Error] {
  if self.level() == 30 {
    return Err(LeafHasNoChildren)
  }
  let lsb = cell_lsb(self.bits)
  let first = self.bits - lsb + (lsb >> 2)
  let step = lsb >> 1
  Ok([
    { bits: first, },
    { bits: first + step, },
    { bits: first + step * 2UL, },
    { bits: first + step * 3UL, },
  ])
}

///|
pub fn CellId::range_min(self : CellId) -> UInt64 {
  self.bits - (cell_lsb(self.bits) - 1UL)
}

///|
pub fn CellId::range_max(self : CellId) -> UInt64 {
  self.bits + (cell_lsb(self.bits) - 1UL)
}

///|
pub fn CellId::contains(self : CellId, other : CellId) -> Bool {
  self.range_min() <= other.bits && other.bits <= self.range_max()
}

///|
pub fn CellId::intersects(self : CellId, other : CellId) -> Bool {
  other.range_min() <= self.range_max() && other.range_max() >= self.range_min()
}

///|
pub fn CellId::from_face_pos_level(
  face : Int32,
  pos : UInt64,
  level : Int32,
) -> Result[CellId, S2Error] {
  if face < 0 || face >= 6 {
    return Err(InvalidFace)
  }
  if level < 0 || level > 30 {
    return Err(InvalidLevel)
  }
  if pos >= 1UL << 61 {
    return Err(InvalidPosition)
  }
  let lsb = 1UL << (2 * (30 - level))
  let bits = ((face.to_uint64() << 61) + pos) | 1UL
  Ok({ bits: (bits & (lsb - 1UL).lnot()) | lsb, })
}

///|
pub fn CellId::from_token(token : String) -> Result[CellId, S2Error] {
  let len = token.length()
  if len < 1 || len > 16 {
    return Err(InvalidToken)
  }
  let mut value = 0UL
  for ch in token {
    let n = ch.to_int()
    let digit = if n >= 48 && n <= 57 {
      n - 48
    } else if n >= 97 && n <= 102 {
      n - 87
    } else if n >= 65 && n <= 70 {
      n - 55
    } else {
      return Err(InvalidToken)
    }
    value = (value << 4) | digit.to_uint64()
  }
  if len < 16 {
    value = value << (4 * (16 - len))
  }
  match CellId::from_raw(value) {
    Ok(id) => Ok(id)
    Err(_) => Err(InvalidToken)
  }
}

///|
pub fn CellId::to_token(self : CellId) -> String {
  let mut value = self.bits
  let mut end = 16
  while (value & 15UL) == 0UL {
    value = value >> 4
    end = end - 1
  }
  let hex = value.to_string(radix=16)
  let mut result = ""
  for _ in 0..<(end - hex.length()) {
    result = result + "0"
  }
  result + hex
}

///|
pub fn CellId::next(self : CellId) -> Result[CellId, S2Error] {
  CellId::from_raw(self.bits + (cell_lsb(self.bits) << 1))
}

///|
pub fn CellId::prev(self : CellId) -> Result[CellId, S2Error] {
  let step = cell_lsb(self.bits) << 1
  if self.bits < step {
    Err(InvalidCellId)
  } else {
    CellId::from_raw(self.bits - step)
  }
}
