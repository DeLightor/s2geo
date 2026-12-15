// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/{cell,stuv,point,point_measures}.go,
// Copyright 2014, 2018 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with checked vertex indices.

///|
#derive(Eq, Debug)
pub struct Cell {
  priv cell_id : CellId
}

///|
pub fn Cell::from_cell_id(id : CellId) -> Cell {
  { cell_id: id, }
}

///|
pub fn Cell::id(self : Cell) -> CellId {
  self.cell_id
}

///|
pub fn Cell::face(self : Cell) -> Int32 {
  self.cell_id.face()
}

///|
pub fn Cell::level(self : Cell) -> Int32 {
  self.cell_id.level()
}

///|
pub fn Cell::orientation(self : Cell) -> Int32 {
  let delta = [1, 0, 0, 3]
  let mut orientation = self.face() & 1
  for bit in 0..<self.level() {
    let pos = ((self.cell_id.bits >> (59 - 2 * bit)) & 3UL).to_int()
    orientation = orientation ^ delta[pos]
  }
  orientation
}

///|
pub fn Cell::is_leaf(self : Cell) -> Bool {
  self.cell_id.is_leaf()
}

///|
fn Cell::uv_bounds(self : Cell) -> (Double, Double, Double, Double) {
  let (i, j) = self.cell_id.lower_ij()
  let size = 1 << (30 - self.level())
  let scale = 1.0 / 1073741824.0
  (
    st_to_uv(i.to_double() * scale),
    st_to_uv((i + size).to_double() * scale),
    st_to_uv(j.to_double() * scale),
    st_to_uv((j + size).to_double() * scale),
  )
}

///|
fn cell_face_point(face : Int32, u : Double, v : Double) -> Point3 {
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
fn cell_normalize(point : Point3) -> Point3 {
  let norm = (point.x * point.x + point.y * point.y + point.z * point.z).sqrt()
  { x: point.x / norm, y: point.y / norm, z: point.z / norm, }
}

///|
pub fn Cell::vertex(self : Cell, index : Int32) -> Result[Point3, S2Error] {
  if index < 0 || index > 3 {
    return Err(InvalidVertex)
  }
  let (ulo, uhi, vlo, vhi) = self.uv_bounds()
  let u = if index == 1 || index == 2 { uhi } else { ulo }
  let v = if index >= 2 { vhi } else { vlo }
  Ok(cell_normalize(cell_face_point(self.face(), u, v)))
}

///|
pub fn Cell::vertices(self : Cell) -> Array[Point3] {
  let (ulo, uhi, vlo, vhi) = self.uv_bounds()
  let face = self.face()
  [
    cell_normalize(cell_face_point(face, ulo, vlo)),
    cell_normalize(cell_face_point(face, uhi, vlo)),
    cell_normalize(cell_face_point(face, uhi, vhi)),
    cell_normalize(cell_face_point(face, ulo, vhi)),
  ]
}

///|
pub fn Cell::vertices_latlng(self : Cell) -> Array[LatLng] {
  let result : Array[LatLng] = []
  for point in self.vertices() {
    result.push({
      lat: @math.atan2(point.z, (point.x * point.x + point.y * point.y).sqrt()) *
      (180.0 / 3.141592653589793),
      lng: @math.atan2(point.y, point.x) * (180.0 / 3.141592653589793),
    })
  }
  result
}

///|
pub fn Cell::center(self : Cell) -> Point3 {
  self.cell_id.to_point()
}

///|
pub fn Cell::contains_cell(self : Cell, other : Cell) -> Bool {
  self.cell_id.contains(other.cell_id)
}

///|
pub fn Cell::may_intersect(self : Cell, other : Cell) -> Bool {
  self.cell_id.intersects(other.cell_id)
}

///|
pub fn Cell::contains_point(self : Cell, point : Point3) -> Bool {
  let (ulo, uhi, vlo, vhi) = self.uv_bounds()
  self.contains_point_with_bounds(point, ulo, uhi, vlo, vhi)
}

///|
fn Cell::contains_point_with_bounds(
  self : Cell,
  point : Point3,
  ulo : Double,
  uhi : Double,
  vlo : Double,
  vhi : Double,
) -> Bool {
  let face = self.face()
  if (face == 0 && point.x <= 0.0) ||
    (face == 1 && point.y <= 0.0) ||
    (face == 2 && point.z <= 0.0) ||
    (face == 3 && point.x >= 0.0) ||
    (face == 4 && point.y >= 0.0) ||
    (face == 5 && point.z >= 0.0) {
    return false
  }
  let (u, v) = match face {
    0 => (point.y / point.x, point.z / point.x)
    1 => (-point.x / point.y, point.z / point.y)
    2 => (-point.x / point.z, -point.y / point.z)
    3 => (point.z / point.x, point.y / point.x)
    4 => (point.z / point.y, -point.x / point.y)
    _ => (-point.y / point.z, -point.x / point.z)
  }
  let epsilon = 0.0000000000000002220446049250313
  let margin = (1.125 + epsilon) * epsilon
  u >= ulo - margin &&
  u <= uhi + margin &&
  v >= vlo - margin &&
  v <= vhi + margin
}

///|
fn cell_vec_add(a : Point3, b : Point3) -> Point3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z, }
}

///|
fn cell_vec_sub(a : Point3, b : Point3) -> Point3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z, }
}

///|
fn cell_vec_cross(a : Point3, b : Point3) -> Point3 {
  {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  }
}

///|
fn cell_vec_norm(a : Point3) -> Double {
  (a.x * a.x + a.y * a.y + a.z * a.z).sqrt()
}

///|
fn cell_vec_dot(a : Point3, b : Point3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn cell_vec_neg(point : Point3) -> Point3 {
  { x: -point.x, y: -point.y, z: -point.z, }
}

///|
fn cell_u_norm(face : Int32, u : Double) -> Point3 {
  match face {
    0 => { x: u, y: -1.0, z: 0.0, }
    1 => { x: 1.0, y: u, z: 0.0, }
    2 => { x: 1.0, y: 0.0, z: u, }
    3 => { x: -u, y: 0.0, z: 1.0, }
    4 => { x: 0.0, y: -u, z: 1.0, }
    _ => { x: 0.0, y: -1.0, z: -u, }
  }
}

///|
fn cell_v_norm(face : Int32, v : Double) -> Point3 {
  match face {
    0 => { x: -v, y: 0.0, z: 1.0, }
    1 => { x: 0.0, y: -v, z: 1.0, }
    2 => { x: 0.0, y: -1.0, z: -v, }
    3 => { x: v, y: -1.0, z: 0.0, }
    4 => { x: 1.0, y: v, z: 0.0, }
    _ => { x: 1.0, y: 0.0, z: v, }
  }
}

///|
fn Cell::edge_with_bounds(
  self : Cell,
  index : Int32,
  ulo : Double,
  uhi : Double,
  vlo : Double,
  vhi : Double,
) -> Point3 {
  let normal = match index {
    0 => cell_v_norm(self.face(), vlo)
    1 => cell_u_norm(self.face(), uhi)
    2 => cell_vec_neg(cell_v_norm(self.face(), vhi))
    _ => cell_vec_neg(cell_u_norm(self.face(), ulo))
  }
  cell_normalize(normal)
}

///|
fn cell_stable_angle(a : Point3, b : Point3) -> Double {
  2.0 *
  @math.atan2(
    cell_vec_norm(cell_vec_sub(a, b)),
    cell_vec_norm(cell_vec_add(a, b)),
  )
}

///|
fn cell_vector_angle(a : Point3, b : Point3) -> Double {
  @math.atan2(
    cell_vec_norm(cell_vec_cross(a, b)),
    a.x * b.x + a.y * b.y + a.z * b.z,
  )
}

///|
fn cell_point_cross(a : Point3, b : Point3) -> Point3 {
  let normal = cell_vec_cross(cell_vec_add(a, b), cell_vec_sub(b, a))
  if normal.x == 0.0 && normal.y == 0.0 && normal.z == 0.0 {
    let axis = if a.x.abs() > a.y.abs() {
      if a.x.abs() > a.z.abs() {
        0
      } else {
        2
      }
    } else if a.y.abs() > a.z.abs() {
      1
    } else {
      2
    }
    let other : Point3 = match axis {
      0 => { x: 0.0, y: 0.0, z: 1.0, }
      1 => { x: 1.0, y: 0.0, z: 0.0, }
      _ => { x: 0.0, y: 1.0, z: 0.0, }
    }
    return cell_normalize(cell_vec_cross(a, other))
  }
  normal
}

///|
fn cell_triangle_area(a : Point3, b : Point3, c : Point3) -> Double {
  let sa = cell_stable_angle(b, c)
  let sb = cell_stable_angle(c, a)
  let sc = cell_stable_angle(a, b)
  let semiperimeter = 0.5 * (sa + sb + sc)
  if semiperimeter >= 0.0003 {
    let largest = if sa > sb {
      if sa > sc {
        sa
      } else {
        sc
      }
    } else if sb > sc {
      sb
    } else {
      sc
    }
    let dmin = semiperimeter - largest
    if dmin <
      0.01 *
      semiperimeter *
      semiperimeter *
      semiperimeter *
      semiperimeter *
      semiperimeter {
      let ab = cell_point_cross(a, b)
      let bc = cell_point_cross(b, c)
      let ac = cell_point_cross(a, c)
      let area = (cell_vector_angle(ab, ac) -
      cell_vector_angle(ab, bc) +
      cell_vector_angle(bc, ac)).clamp(min=0.0, max=3.141592653589793)
      if dmin < semiperimeter * 0.1 * (area + 0.000000000000005) {
        return area
      }
    }
  }
  let product = @math.tan(0.5 * semiperimeter) *
    @math.tan(0.5 * (semiperimeter - sa)) *
    @math.tan(0.5 * (semiperimeter - sb)) *
    @math.tan(0.5 * (semiperimeter - sc))
  4.0 * @math.atan((if product < 0.0 { 0.0 } else { product }).sqrt())
}

///|
pub fn Cell::exact_area(self : Cell) -> Double {
  let vertices = self.vertices()
  cell_triangle_area(vertices[0], vertices[1], vertices[2]) +
  cell_triangle_area(vertices[0], vertices[2], vertices[3])
}

///|
pub fn Cell::average_area(self : Cell) -> Double {
  0x4000c152382d7366UL.reinterpret_as_double() /
  (1UL << (2 * self.level())).to_double()
}

///|
pub fn Cell::approx_area(self : Cell) -> Double {
  if self.level() < 2 {
    return self.average_area()
  }
  let vertices = self.vertices()
  let flat = 0.5 *
    cell_vec_norm(
      cell_vec_cross(
        cell_vec_sub(vertices[2], vertices[0]),
        cell_vec_sub(vertices[3], vertices[1]),
      ),
    )
  let ratio = flat / 3.141592653589793
  flat * 2.0 / (1.0 + (1.0 - (if ratio < 1.0 { ratio } else { 1.0 })).sqrt())
}

///|
fn Cell::corner_latlng(self : Cell, i : Int32, j : Int32) -> (Double, Double) {
  let (ulo, uhi, vlo, vhi) = self.uv_bounds()
  let point = cell_face_point(
    self.face(),
    if i == 0 {
      ulo
    } else {
      uhi
    },
    if j == 0 {
      vlo
    } else {
      vhi
    },
  )
  (
    @math.atan2(point.z, (point.x * point.x + point.y * point.y).sqrt()),
    @math.atan2(point.y, point.x),
  )
}

///|
pub fn Cell::rect_bound(self : Cell) -> LatLngRect {
  let pi = 3.141592653589793
  let epsilon = 0.0000000000000002220446049250313
  if self.level() > 0 {
    let (ulo, uhi, vlo, vhi) = self.uv_bounds()
    let u = ulo + uhi
    let v = vlo + vhi
    let i = if self.face() == 3 || self.face() == 4 {
      if u > 0.0 {
        1
      } else {
        0
      }
    } else if u < 0.0 {
      1
    } else {
      0
    }
    let j = if self.face() == 0 || self.face() == 1 {
      if v > 0.0 {
        1
      } else {
        0
      }
    } else if v < 0.0 {
      1
    } else {
      0
    }
    let (lat1, _) = self.corner_latlng(i, j)
    let (lat2, _) = self.corner_latlng(1 - i, 1 - j)
    let (_, lng1) = self.corner_latlng(i, 1 - j)
    let (_, lng2) = self.corner_latlng(1 - i, j)
    let lng = rect_s1_add_point(
      rect_s1_add_point(S1Interval::empty(), lng1),
      lng2,
    )
    let bounds : LatLngRect = {
      lat: {
        lo: if lat1 < lat2 {
          lat1
        } else {
          lat2
        },
        hi: if lat1 > lat2 {
          lat1
        } else {
          lat2
        },
      },
      lng,
    }
    let result = bounds.expanded(2.0 * epsilon, 2.0 * epsilon)
    if result.lat.lo == -pi / 2.0 || result.lat.hi == pi / 2.0 {
      return { lat: result.lat, lng: S1Interval::full(), }
    }
    return result
  }
  let pole_min = @math.asin((1.0 / 3.0).sqrt()) - 0.5 * epsilon
  let bounds : LatLngRect = match self.face() {
    0 =>
      {
        lat: { lo: -pi / 4.0, hi: pi / 4.0, },
        lng: { lo: -pi / 4.0, hi: pi / 4.0, },
      }
    1 =>
      {
        lat: { lo: -pi / 4.0, hi: pi / 4.0, },
        lng: { lo: pi / 4.0, hi: 3.0 * pi / 4.0, },
      }
    2 => { lat: { lo: pole_min, hi: pi / 2.0, }, lng: S1Interval::full(), }
    3 =>
      {
        lat: { lo: -pi / 4.0, hi: pi / 4.0, },
        lng: { lo: 3.0 * pi / 4.0, hi: -3.0 * pi / 4.0, },
      }
    4 =>
      {
        lat: { lo: -pi / 4.0, hi: pi / 4.0, },
        lng: { lo: -3.0 * pi / 4.0, hi: -pi / 4.0, },
      }
    _ => { lat: { lo: -pi / 2.0, hi: -pole_min, }, lng: S1Interval::full(), }
  }
  bounds.expanded(epsilon, 0.0)
}

///|
pub fn Cell::cap_bound(self : Cell) -> Cap {
  let (ulo, uhi, vlo, vhi) = self.uv_bounds()
  let center = cell_normalize(
    cell_face_point(self.face(), 0.5 * (ulo + uhi), 0.5 * (vlo + vhi)),
  )
  let mut bound : Cap = { center_point: center, chord: 0.0, }
  for vertex in self.vertices() {
    let chord = cap_chord_distance(center, vertex)
    if chord > bound.chord {
      bound = { center_point: center, chord, }
    }
  }
  bound
}
