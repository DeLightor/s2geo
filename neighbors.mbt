// Copyright 2026 The s2geo Authors.
// Based on github.com/golang/geo/s2/{cellid,stuv}.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit; neighbor enumeration has an explicit output budget.

///|
fn CellId::lower_ij(self : CellId) -> (Int32, Int32) {
  let pos_to_ij = [[0, 1, 3, 2], [0, 2, 3, 1], [3, 2, 0, 1], [3, 1, 0, 2]]
  let delta = [1, 0, 0, 3]
  let mut orientation = self.face() & 1
  let mut i = 0
  let mut j = 0
  let level = self.level()
  for bit in 0..<level {
    let pos = ((self.bits >> (59 - 2 * bit)) & 3UL).to_int()
    let ij = pos_to_ij[orientation][pos]
    i = (i << 1) | (ij >> 1)
    j = (j << 1) | (ij & 1)
    orientation = orientation ^ delta[pos]
  }
  (i << (30 - level), j << (30 - level))
}

///|
fn wrapped_neighbor(
  face : Int32,
  i : Int32,
  j : Int32,
  level : Int32,
) -> CellId {
  let size = 1073741824
  if i >= 0 && i < size && j >= 0 && j < size {
    match CellId::from_face_ij(face, i, j) {
      Ok(id) =>
        match id.parent(level) {
          Ok(parent) => parent
          Err(_) => abort("invalid level")
        }
      Err(_) => abort("invalid face or IJ")
    }
  } else {
    let ii = if i < -1 { -1 } else if i > size { size } else { i }
    let jj = if j < -1 { -1 } else if j > size { size } else { j }
    let limit = 1.0000000000000002
    let u = ((2.0 * ii.to_double() + 1.0 - 1073741824.0) / 1073741824.0).clamp(
      min=-limit,
      max=limit,
    )
    let v = ((2.0 * jj.to_double() + 1.0 - 1073741824.0) / 1073741824.0).clamp(
      min=-limit,
      max=limit,
    )
    let p : Point3 = match face {
      0 => { x: 1.0, y: u, z: v, }
      1 => { x: -u, y: 1.0, z: v, }
      2 => { x: -u, y: -v, z: 1.0, }
      3 => { x: -1.0, y: -v, z: -u, }
      4 => { x: v, y: -1.0, z: -u, }
      _ => { x: v, y: u, z: -1.0, }
    }
    let ax = p.x.abs()
    let ay = p.y.abs()
    let az = p.z.abs()
    let axis = if ax > ay {
      if ax > az {
        0
      } else {
        2
      }
    } else if ay > az {
      1
    } else {
      2
    }
    let f = if (axis == 0 && p.x < 0.0) ||
      (axis == 1 && p.y < 0.0) ||
      (axis == 2 && p.z < 0.0) {
      axis + 3
    } else {
      axis
    }
    let (uu, vv) = match f {
      0 => (p.y / p.x, p.z / p.x)
      1 => (-p.x / p.y, p.z / p.y)
      2 => (-p.x / p.z, -p.y / p.z)
      3 => (p.z / p.x, p.y / p.x)
      4 => (p.z / p.y, -p.x / p.y)
      _ => (-p.y / p.z, -p.x / p.z)
    }
    match
      CellId::from_face_ij(
        f,
        st_to_ij(0.5 * (uu + 1.0)),
        st_to_ij(0.5 * (vv + 1.0)),
      ) {
      Ok(id) =>
        match id.parent(level) {
          Ok(parent) => parent
          Err(_) => abort("invalid level")
        }
      Err(_) => abort("invalid wrapped face or IJ")
    }
  }
}

///|
pub fn CellId::edge_neighbors(self : CellId) -> Array[CellId] {
  let level = self.level()
  let size = 1 << (30 - level)
  let (i, j) = self.lower_ij()
  let face = self.face()
  [
    wrapped_neighbor(face, i, j - size, level),
    wrapped_neighbor(face, i + size, j, level),
    wrapped_neighbor(face, i, j + size, level),
    wrapped_neighbor(face, i - size, j, level),
  ]
}

///|
pub fn CellId::all_neighbors(
  self : CellId,
  level : Int32,
  max_output : Int32,
) -> Result[Array[CellId], S2Error] {
  if level < self.level() || level > 30 {
    return Err(InvalidLevel)
  }
  let count = (4UL << (level - self.level())) + 4UL
  if max_output < 0 || count > max_output.to_uint64() {
    return Err(ResourceLimit)
  }
  let size = 1 << (30 - self.level())
  let step = 1 << (30 - level)
  let (i, j) = self.lower_ij()
  let face = self.face()
  let result : Array[CellId] = []
  let mut k = -step
  while true {
    if k >= 0 && k < size {
      result.push(wrapped_neighbor(face, i + k, j - step, level))
      result.push(wrapped_neighbor(face, i + k, j + size, level))
    }
    result.push(wrapped_neighbor(face, i - step, j + k, level))
    result.push(wrapped_neighbor(face, i + size, j + k, level))
    if k >= size {
      break
    }
    k = k + step
  }
  Ok(result)
}
