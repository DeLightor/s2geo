// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/cap.go and s1/chordangle.go,
// Copyright 2014, 2015 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with checked finite inputs and unit centers.

///|
#derive(Eq, Debug)
pub struct Cap {
  priv center_point : Point3
  priv chord : Double
}

///|
fn cap_is_unit(point : Point3) -> Bool {
  (point.x * point.x + point.y * point.y + point.z * point.z - 1.0).abs() <=
  0.00000000000005
}

///|
fn cap_chord_distance(a : Point3, b : Point3) -> Double {
  let delta = cell_vec_sub(a, b)
  let distance = delta.x * delta.x + delta.y * delta.y + delta.z * delta.z
  if distance > 4.0 {
    4.0
  } else {
    distance
  }
}

///|
fn cap_chord_add(first : Double, second : Double) -> Double {
  if second == 0.0 {
    return first
  }
  if first + second >= 4.0 {
    return 4.0
  }
  let x = first * (1.0 - 0.25 * second)
  let y = second * (1.0 - 0.25 * first)
  let result = x + y + 2.0 * (x * y).sqrt()
  if result > 4.0 {
    4.0
  } else {
    result
  }
}

///|
pub fn Cap::empty() -> Cap {
  { center_point: { x: 1.0, y: 0.0, z: 0.0, }, chord: -1.0, }
}

///|
pub fn Cap::full() -> Cap {
  { center_point: { x: 1.0, y: 0.0, z: 0.0, }, chord: 4.0, }
}

///|
pub fn Cap::from_point(center : Point3) -> Result[Cap, S2Error] {
  if !cap_is_unit(center) {
    return Err(InvalidPoint)
  }
  Ok({ center_point: center, chord: 0.0, })
}

///|
pub fn Cap::from_center_angle(
  center : Point3,
  angle : Angle,
) -> Result[Cap, S2Error] {
  if !cap_is_unit(center) {
    return Err(InvalidPoint)
  }
  let radians = angle.radians()
  if radians < 0.0 {
    return Ok({ center_point: center, chord: -1.0, })
  }
  let bounded = if radians > 3.141592653589793 {
    3.141592653589793
  } else {
    radians
  }
  let length = 2.0 * @math.sin(0.5 * bounded)
  Ok({ center_point: center, chord: length * length, })
}

///|
pub fn Cap::from_center_height(
  center : Point3,
  height : Double,
) -> Result[Cap, S2Error] {
  if !finite(height) {
    return Err(NonFinite)
  }
  if !cap_is_unit(center) {
    return Err(InvalidPoint)
  }
  let chord = 2.0 * height
  Ok({ center_point: center, chord: if chord > 4.0 { 4.0 } else { chord }, })
}

///|
pub fn Cap::from_center_area(
  center : Point3,
  area : Double,
) -> Result[Cap, S2Error] {
  if !finite(area) {
    return Err(NonFinite)
  }
  if !cap_is_unit(center) {
    return Err(InvalidPoint)
  }
  let chord = area / 3.141592653589793
  Ok({ center_point: center, chord: if chord > 4.0 { 4.0 } else { chord }, })
}

///|
pub fn Cap::is_empty(self : Cap) -> Bool {
  self.chord < 0.0
}

///|
pub fn Cap::is_full(self : Cap) -> Bool {
  self.chord == 4.0
}

///|
pub fn Cap::is_valid(self : Cap) -> Bool {
  cap_is_unit(self.center_point) && self.chord <= 4.0
}

///|
pub fn Cap::center(self : Cap) -> Point3 {
  self.center_point
}

///|
pub fn Cap::height(self : Cap) -> Double {
  0.5 * self.chord
}

///|
pub fn Cap::radius(self : Cap) -> Double {
  if self.is_empty() {
    -1.0
  } else {
    2.0 * @math.asin(0.5 * self.chord.sqrt())
  }
}

///|
pub fn Cap::area(self : Cap) -> Double {
  2.0 *
  3.141592653589793 *
  (if self.height() < 0.0 { 0.0 } else { self.height() })
}

///|
pub fn Cap::contains_point(self : Cap, point : Point3) -> Bool {
  cap_chord_distance(self.center_point, point) <= self.chord
}

///|
pub fn Cap::contains_cap(self : Cap, other : Cap) -> Bool {
  self.is_full() ||
  other.is_empty() ||
  self.chord >=
  cap_chord_add(
    cap_chord_distance(self.center_point, other.center_point),
    other.chord,
  )
}

///|
pub fn Cap::intersects_cap(self : Cap, other : Cap) -> Bool {
  !self.is_empty() &&
  !other.is_empty() &&
  cap_chord_add(self.chord, other.chord) >=
  cap_chord_distance(self.center_point, other.center_point)
}

///|
pub fn Cap::add_point(self : Cap, point : Point3) -> Result[Cap, S2Error] {
  if !cap_is_unit(point) {
    return Err(InvalidPoint)
  }
  if self.is_empty() {
    return Ok({ center_point: point, chord: 0.0, })
  }
  let chord = cap_chord_distance(self.center_point, point)
  Ok({
    center_point: self.center_point,
    chord: if chord > self.chord {
      chord
    } else {
      self.chord
    },
  })
}

///|
pub fn Cap::cap_bound(self : Cap) -> Cap {
  self
}

///|
pub fn Cap::rect_bound(self : Cap) -> LatLngRect {
  if self.is_empty() {
    return LatLngRect::empty()
  }
  let pi = 3.141592653589793
  let latitude = @math.atan2(
    self.center_point.z,
    (self.center_point.x * self.center_point.x +
    self.center_point.y * self.center_point.y).sqrt(),
  )
  let angle = self.radius()
  let lower = latitude - angle
  let upper = latitude + angle
  let lat : R1Interval = {
    lo: if lower <= -pi / 2.0 {
      -pi / 2.0
    } else {
      lower
    },
    hi: if upper >= pi / 2.0 {
      pi / 2.0
    } else {
      upper
    },
  }
  if lower <= -pi / 2.0 || upper >= pi / 2.0 {
    return { lat, lng: S1Interval::full(), }
  }
  let sin_a = (self.chord * (1.0 - 0.25 * self.chord)).sqrt()
  let sin_c = @math.cos(latitude)
  if sin_a > sin_c {
    return { lat, lng: S1Interval::full(), }
  }
  let delta = @math.asin(sin_a / sin_c)
  let longitude = @math.atan2(self.center_point.y, self.center_point.x)
  {
    lat,
    lng: { lo: rect_wrap(longitude - delta), hi: rect_wrap(longitude + delta), },
  }
}

///|
fn Cap::complement(self : Cap) -> Cap {
  if self.is_full() {
    return Cap::empty()
  }
  if self.is_empty() {
    return Cap::full()
  }
  { center_point: cell_vec_neg(self.center_point), chord: 4.0 - self.chord, }
}

///|
fn Cap::intersects_cell_interior(
  self : Cap,
  cell : Cell,
  ulo : Double,
  uhi : Double,
  vlo : Double,
  vhi : Double,
  a : Point3,
  b : Point3,
  c : Point3,
  d : Point3,
) -> Bool {
  if self.chord >= 2.0 || self.is_empty() {
    return false
  }
  if cell.contains_point_with_bounds(self.center_point, ulo, uhi, vlo, vhi) {
    return true
  }
  let sin2 = self.chord * (1.0 - 0.25 * self.chord)
  let center_norm2 = cell_vec_dot(self.center_point, self.center_point)
  let unit_roundoff = 1.1102230246251565e-16
  // Constructors accept centers within cap_is_unit's tolerance, so account
  // for that normalization error as well as arithmetic rounding.
  let center_error = (center_norm2 - 1.0).abs()
  for index in 0..<4 {
    let edge = cell.edge_with_bounds(index, ulo, uhi, vlo, vhi)
    let dot = cell_vec_dot(self.center_point, edge)
    if dot > 0.0 {
      continue
    }
    let scale = (center_norm2 * cell_vec_dot(edge, edge)).sqrt()
    if -dot >
      sin2.sqrt() * scale + (32.0 * unit_roundoff + center_error) * scale {
      return false
    }
    let direction = cell_vec_cross(edge, self.center_point)
    // Use the operands' scale: the cross product itself may nearly cancel.
    let dir_eps = 32.0 * unit_roundoff * scale
    let (first, second) = match index {
      0 => (a, b)
      1 => (b, c)
      2 => (c, d)
      _ => (d, a)
    }
    if cell_vec_dot(direction, first) <= dir_eps &&
      cell_vec_dot(direction, second) >= -dir_eps {
      return true
    }
  }
  false
}

///|
pub fn Cap::contains_cell(self : Cap, cell : Cell) -> Bool {
  let (ulo, uhi, vlo, vhi) = cell.uv_bounds()
  let face = cell.face()
  let a = cell_normalize(cell_face_point(face, ulo, vlo))
  let b = cell_normalize(cell_face_point(face, uhi, vlo))
  let c = cell_normalize(cell_face_point(face, uhi, vhi))
  let d = cell_normalize(cell_face_point(face, ulo, vhi))
  if !self.contains_point(a) ||
    !self.contains_point(b) ||
    !self.contains_point(c) ||
    !self.contains_point(d) {
    return false
  }
  !self
  .complement()
  .intersects_cell_interior(cell, ulo, uhi, vlo, vhi, a, b, c, d)
}

///|
fn Cap::may_contain_vertex(self : Cap, vertex : Point3) -> Bool {
  let distance = cap_chord_distance(self.center_point, vertex)
  let scale = if distance > self.chord { distance } else { self.chord }
  distance <= self.chord + 32.0 * 1.1102230246251565e-16 * scale
}

///|
pub fn Cap::may_intersect_cell(self : Cap, cell : Cell) -> Bool {
  if self.is_empty() {
    return false
  }
  let (ulo, uhi, vlo, vhi) = cell.uv_bounds()
  let face = cell.face()
  let a = cell_normalize(cell_face_point(face, ulo, vlo))
  let b = cell_normalize(cell_face_point(face, uhi, vlo))
  let c = cell_normalize(cell_face_point(face, uhi, vhi))
  let d = cell_normalize(cell_face_point(face, ulo, vhi))
  if self.may_contain_vertex(a) ||
    self.may_contain_vertex(b) ||
    self.may_contain_vertex(c) ||
    self.may_contain_vertex(d) {
    return true
  }
  self.intersects_cell_interior(cell, ulo, uhi, vlo, vhi, a, b, c, d)
}

///|
pub fn Cap::union(self : Cap, other : Cap) -> Cap {
  let (larger, smaller) = if self.chord < other.chord {
    (other, self)
  } else {
    (self, other)
  }
  if larger.is_full() || smaller.is_empty() {
    return larger
  }
  let first_radius = larger.radius()
  let second_radius = smaller.radius()
  let distance = cell_vector_angle(larger.center_point, smaller.center_point)
  if first_radius >= distance + second_radius {
    return larger
  }
  let radius = 0.5 * (distance + first_radius + second_radius)
  let interpolation = 0.5 * (distance - first_radius + second_radius)
  let normal = cell_point_cross(larger.center_point, smaller.center_point)
  let tangent = cell_vec_cross(normal, larger.center_point)
  let sine = @math.sin(interpolation) / cell_vec_norm(tangent)
  let cosine = @math.cos(interpolation)
  let center = cell_normalize({
    x: larger.center_point.x * cosine + tangent.x * sine,
    y: larger.center_point.y * cosine + tangent.y * sine,
    z: larger.center_point.z * cosine + tangent.z * sine,
  })
  let bounded = if radius > 3.141592653589793 {
    3.141592653589793
  } else {
    radius
  }
  let length = 2.0 * @math.sin(0.5 * bounded)
  { center_point: center, chord: length * length, }
}
