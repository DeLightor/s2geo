// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/{cellid,stuv,latlng}.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with checked inputs and bitwise Hilbert traversal.

///|
#derive(Eq, Debug)
pub struct Point3 {
  x : Double
  y : Double
  z : Double
}

///|
pub fn Point3::new(
  x : Double,
  y : Double,
  z : Double,
) -> Result[Point3, S2Error] {
  if x.is_nan() ||
    y.is_nan() ||
    z.is_nan() ||
    x.is_inf() ||
    y.is_inf() ||
    z.is_inf() {
    Err(NonFinite)
  } else if x == 0.0 && y == 0.0 && z == 0.0 {
    Err(ZeroVector)
  } else {
    Ok({ x, y, z, })
  }
}

///|
#derive(Eq, Debug)
pub struct LatLng {
  lat : Double
  lng : Double
}

///|
pub fn LatLng::from_degrees(
  lat : Double,
  lng : Double,
) -> Result[LatLng, S2Error] {
  if lat.is_nan() || lng.is_nan() || lat.is_inf() || lng.is_inf() {
    return Err(NonFinite)
  }
  if lat < -90.0 || lat > 90.0 {
    return Err(LatitudeOutOfRange)
  }
  if lng < -180.0 || lng > 180.0 {
    return Err(LongitudeOutOfRange)
  }
  Ok({ lat, lng, })
}

///|
pub fn CellId::from_face_ij(
  face : Int32,
  i : Int32,
  j : Int32,
) -> Result[CellId, S2Error] {
  if face < 0 || face >= 6 {
    return Err(InvalidFace)
  }
  if i < 0 || j < 0 || i >= 1073741824 || j >= 1073741824 {
    return Err(InvalidIJ)
  }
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
  Ok({ bits: (face.to_uint64() << 61) | (position << 1) | 1UL, })
}

///|
fn uv_to_st(u : Double) -> Double {
  if u >= 0.0 {
    0.5 * (1.0 + 3.0 * u).sqrt()
  } else {
    1.0 - 0.5 * (1.0 - 3.0 * u).sqrt()
  }
}

///|
fn st_to_ij(s : Double) -> Int32 {
  let n = (s * 1073741824.0).to_int()
  if n < 0 {
    0
  } else if n >= 1073741824 {
    1073741823
  } else {
    n
  }
}

///|
pub fn CellId::from_point(p : Point3) -> CellId {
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
  let face = if (axis == 0 && p.x < 0.0) ||
    (axis == 1 && p.y < 0.0) ||
    (axis == 2 && p.z < 0.0) {
    axis + 3
  } else {
    axis
  }
  let (u, v) = match face {
    0 => (p.y / p.x, p.z / p.x)
    1 => (-p.x / p.y, p.z / p.y)
    2 => (-p.x / p.z, -p.y / p.z)
    3 => (p.z / p.x, p.y / p.x)
    4 => (p.z / p.y, -p.x / p.y)
    _ => (-p.y / p.z, -p.x / p.z)
  }
  // The selected cube face and clamped IJ coordinates are valid by construction.
  match
    CellId::from_face_ij(face, st_to_ij(uv_to_st(u)), st_to_ij(uv_to_st(v))) {
    Ok(id) => id
    Err(_) => abort("internal S2 projection error")
  }
}

///|
pub fn CellId::from_lat_lng(ll : LatLng) -> CellId {
  let lat = ll.lat * (3.141592653589793 / 180.0)
  let lng = ll.lng * (3.141592653589793 / 180.0)
  let cos_lat = go_trig(lat, true)
  CellId::from_point({
    x: go_trig(lng, true) * cos_lat,
    y: go_trig(lng, false) * cos_lat,
    z: go_trig(lat, false),
  })
}

///|
pub fn Point3::x(self : Point3) -> Double {
  self.x
}

///|
pub fn Point3::y(self : Point3) -> Double {
  self.y
}

///|
pub fn Point3::z(self : Point3) -> Double {
  self.z
}

///|
pub fn LatLng::lat_degrees(self : LatLng) -> Double {
  self.lat
}

///|
pub fn LatLng::lng_degrees(self : LatLng) -> Double {
  self.lng
}

///|
fn st_to_uv(s : Double) -> Double {
  if s >= 0.5 {
    (4.0 * s * s - 1.0) / 3.0
  } else {
    (1.0 - 4.0 * (1.0 - s) * (1.0 - s)) / 3.0
  }
}

///|
fn CellId::center_xyz(self : CellId) -> Point3 {
  let pos_to_ij = [[0, 1, 3, 2], [0, 2, 3, 1], [3, 2, 0, 1], [3, 1, 0, 2]]
  let orientation_delta = [1, 0, 0, 3]
  let face = self.face()
  let level = self.level()
  let mut orientation = face & 1
  let mut i = 0
  let mut j = 0
  for bit in 0..<level {
    let pos = ((self.bits >> (59 - 2 * bit)) & 3UL).to_int()
    let ij = pos_to_ij[orientation][pos]
    i = (i << 1) | (ij >> 1)
    j = (j << 1) | (ij & 1)
    orientation = orientation ^ orientation_delta[pos]
  }
  let size = 1 << (30 - level)
  let s = (i.to_double() + 0.5) * size.to_double() / 1073741824.0
  let t = (j.to_double() + 0.5) * size.to_double() / 1073741824.0
  let u = st_to_uv(s)
  let v = st_to_uv(t)
  match face {
    0 => { x: 1.0, y: u, z: v, }
    1 => { x: -u, y: 1.0, z: v, }
    2 => { x: -u, y: -v, z: 1.0, }
    3 => { x: -1.0, y: -v, z: -u, }
    4 => { x: v, y: -1.0, z: -u, }
    _ => { x: v, y: u, z: -1.0, }
  }
}

///|
pub fn CellId::to_point(self : CellId) -> Point3 {
  let p = self.center_xyz()
  let norm = (p.x * p.x + p.y * p.y + p.z * p.z).sqrt()
  { x: p.x / norm, y: p.y / norm, z: p.z / norm, }
}

///|
pub fn CellId::to_lat_lng(self : CellId) -> LatLng {
  let p = self.center_xyz()
  let degrees = 180.0 / 3.141592653589793
  {
    lat: @math.atan2(p.z, (p.x * p.x + p.y * p.y).sqrt()) * degrees,
    lng: @math.atan2(p.y, p.x) * degrees,
  }
}
