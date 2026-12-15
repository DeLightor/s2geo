// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/rect.go and s1/interval.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit using checked angle and coordinate inputs.

///|
fn rect_s1_length(interval : S1Interval) -> Double {
  let length = interval.hi - interval.lo
  if length >= 0.0 {
    return length
  }
  let wrapped = length + 2.0 * 3.141592653589793
  if wrapped > 0.0 {
    wrapped
  } else {
    -1.0
  }
}

///|
fn rect_s1_fast_contains(interval : S1Interval, point : Double) -> Bool {
  if interval.is_inverted() {
    (point >= interval.lo || point <= interval.hi) && !interval.is_empty()
  } else {
    point >= interval.lo && point <= interval.hi
  }
}

///|
fn rect_s1_contains_interval(interval : S1Interval, other : S1Interval) -> Bool {
  if interval.is_inverted() {
    if other.is_inverted() {
      return other.lo >= interval.lo && other.hi <= interval.hi
    }
    return (other.lo >= interval.lo || other.hi <= interval.hi) &&
      !interval.is_empty()
  }
  if other.is_inverted() {
    return interval.is_full() || other.is_empty()
  }
  other.lo >= interval.lo && other.hi <= interval.hi
}

///|
fn rect_positive_distance(a : Double, b : Double) -> Double {
  let distance = b - a
  if distance >= 0.0 {
    distance
  } else {
    b + 3.141592653589793 - (a - 3.141592653589793)
  }
}

///|
fn rect_s1_add_point(interval : S1Interval, value : Double) -> S1Interval {
  let point = if value == -3.141592653589793 {
    3.141592653589793
  } else {
    value
  }
  if rect_s1_fast_contains(interval, point) {
    return interval
  }
  if interval.is_empty() {
    return { lo: point, hi: point, }
  }
  if rect_positive_distance(point, interval.lo) <
    rect_positive_distance(interval.hi, point) {
    { lo: point, hi: interval.hi, }
  } else {
    { lo: interval.lo, hi: point, }
  }
}

///|
fn rect_s1_union(interval : S1Interval, other : S1Interval) -> S1Interval {
  if other.is_empty() {
    return interval
  }
  if rect_s1_fast_contains(interval, other.lo) {
    if rect_s1_fast_contains(interval, other.hi) {
      return if rect_s1_contains_interval(interval, other) {
        interval
      } else {
        S1Interval::full()
      }
    }
    return { lo: interval.lo, hi: other.hi, }
  }
  if rect_s1_fast_contains(interval, other.hi) {
    return { lo: other.lo, hi: interval.hi, }
  }
  if interval.is_empty() || rect_s1_fast_contains(other, interval.lo) {
    return other
  }
  if rect_positive_distance(other.hi, interval.lo) <
    rect_positive_distance(interval.hi, other.lo) {
    { lo: other.lo, hi: interval.hi, }
  } else {
    { lo: interval.lo, hi: other.hi, }
  }
}

///|
fn rect_s1_intersection(
  interval : S1Interval,
  other : S1Interval,
) -> S1Interval {
  if other.is_empty() {
    return S1Interval::empty()
  }
  if rect_s1_fast_contains(interval, other.lo) {
    if rect_s1_fast_contains(interval, other.hi) {
      return if rect_s1_length(other) < rect_s1_length(interval) {
        other
      } else {
        interval
      }
    }
    return { lo: other.lo, hi: interval.hi, }
  }
  if rect_s1_fast_contains(interval, other.hi) {
    return { lo: interval.lo, hi: other.hi, }
  }
  if rect_s1_fast_contains(other, interval.lo) {
    return interval
  }
  S1Interval::empty()
}

///|
fn rect_wrap(value : Double) -> Double {
  let pi = 3.141592653589793
  if value > pi {
    value - 2.0 * pi
  } else if value < -pi {
    value + 2.0 * pi
  } else {
    value
  }
}

///|
fn rect_s1_expanded(interval : S1Interval, margin : Double) -> S1Interval {
  let epsilon = 0.0000000000000002220446049250313
  let pi = 3.141592653589793
  if margin >= 0.0 {
    if interval.is_empty() {
      return interval
    }
    if rect_s1_length(interval) + 2.0 * margin + 2.0 * epsilon >= 2.0 * pi {
      return S1Interval::full()
    }
  } else {
    if interval.is_full() {
      return interval
    }
    if rect_s1_length(interval) + 2.0 * margin - 2.0 * epsilon <= 0.0 {
      return S1Interval::empty()
    }
  }
  let lo = rect_wrap(interval.lo - margin)
  let hi = rect_wrap(interval.hi + margin)
  { lo: if lo == -pi { pi } else { lo }, hi: if hi == -pi { pi } else { hi }, }
}

///|
#derive(Eq, Debug)
pub struct LatLngRect {
  priv lat : R1Interval
  priv lng : S1Interval
}

///|
/// Construct a rectangle from south, west, north, and east degrees.
/// West greater than east represents a rectangle crossing the date line.
pub fn LatLngRect::from_degrees(
  south : Double,
  west : Double,
  north : Double,
  east : Double,
) -> Result[LatLngRect, S2Error] {
  if !finite(south) || !finite(west) || !finite(north) || !finite(east) {
    return Err(NonFinite)
  }
  if south < -90.0 || south > 90.0 || north < -90.0 || north > 90.0 {
    return Err(LatitudeOutOfRange)
  }
  if west < -180.0 || west > 180.0 || east < -180.0 || east > 180.0 {
    return Err(LongitudeOutOfRange)
  }
  if south > north {
    return Err(InvalidInterval)
  }
  let factor = 3.141592653589793 / 180.0
  let east = if west == 180.0 && east == -180.0 { 180.0 } else { east }
  let lng = S1Interval::from_endpoints(west * factor, east * factor).unwrap()
  Ok({ lat: { lo: south * factor, hi: north * factor, }, lng, })
}

///|
pub fn LatLngRect::empty() -> LatLngRect {
  { lat: R1Interval::empty(), lng: S1Interval::empty(), }
}

///|
pub fn LatLngRect::full() -> LatLngRect {
  {
    lat: { lo: -3.141592653589793 / 2.0, hi: 3.141592653589793 / 2.0, },
    lng: S1Interval::full(),
  }
}

///|
pub fn LatLngRect::from_latlng(point : LatLng) -> LatLngRect {
  let lat = point.lat * (3.141592653589793 / 180.0)
  let lng = point.lng * (3.141592653589793 / 180.0)
  let lng = if lng == -3.141592653589793 { 3.141592653589793 } else { lng }
  { lat: { lo: lat, hi: lat, }, lng: { lo: lng, hi: lng, }, }
}

///|
pub fn LatLngRect::from_center_size(
  center : LatLng,
  lat_size : Angle,
  lng_size : Angle,
) -> LatLngRect {
  let point = LatLngRect::from_latlng(center)
  point.expanded(0.5 * lat_size.radians(), 0.5 * lng_size.radians())
}

///|
fn LatLngRect::expanded(
  self : LatLngRect,
  lat_margin : Double,
  lng_margin : Double,
) -> LatLngRect {
  if self.is_empty() {
    return self
  }
  let lat : R1Interval = {
    lo: self.lat.lo - lat_margin,
    hi: self.lat.hi + lat_margin,
  }
  let lng = rect_s1_expanded(self.lng, lng_margin)
  if lat.lo > lat.hi || lng.is_empty() {
    return LatLngRect::empty()
  }
  let half_pi = 3.141592653589793 / 2.0
  {
    lat: {
      lo: if lat.lo < -half_pi {
        -half_pi
      } else {
        lat.lo
      },
      hi: if lat.hi > half_pi {
        half_pi
      } else {
        lat.hi
      },
    },
    lng,
  }
}

///|
pub fn LatLngRect::is_empty(self : LatLngRect) -> Bool {
  self.lat.is_empty()
}

///|
pub fn LatLngRect::is_full(self : LatLngRect) -> Bool {
  self.lat.lo == -3.141592653589793 / 2.0 &&
  self.lat.hi == 3.141592653589793 / 2.0 &&
  self.lng.is_full()
}

///|
pub fn LatLngRect::is_valid(self : LatLngRect) -> Bool {
  self.lat.lo.abs() <= 3.141592653589793 / 2.0 &&
  self.lat.hi.abs() <= 3.141592653589793 / 2.0 &&
  self.lat.is_empty() == self.lng.is_empty() &&
  self.lng.lo.abs() <= 3.141592653589793 &&
  self.lng.hi.abs() <= 3.141592653589793 &&
  (self.lng.lo != -3.141592653589793 || self.lng.hi == 3.141592653589793) &&
  (self.lng.hi != -3.141592653589793 || self.lng.lo == 3.141592653589793)
}

///|
pub fn LatLngRect::is_point(self : LatLngRect) -> Bool {
  self.lat.lo == self.lat.hi && self.lng.lo == self.lng.hi
}

///|
pub fn LatLngRect::center(self : LatLngRect) -> LatLng {
  let longitude = 0.5 * (self.lng.lo + self.lng.hi)
  let longitude = if self.lng.is_inverted() {
    if longitude <= 0.0 {
      longitude + 3.141592653589793
    } else {
      longitude - 3.141592653589793
    }
  } else {
    longitude
  }
  {
    lat: 0.5 * (self.lat.lo + self.lat.hi) * (180.0 / 3.141592653589793),
    lng: longitude * (180.0 / 3.141592653589793),
  }
}

///|
pub fn LatLngRect::size(self : LatLngRect) -> LatLng {
  {
    lat: (self.lat.hi - self.lat.lo) * (180.0 / 3.141592653589793),
    lng: rect_s1_length(self.lng) * (180.0 / 3.141592653589793),
  }
}

///|
pub fn LatLngRect::area(self : LatLngRect) -> Double {
  if self.is_empty() {
    return 0.0
  }
  rect_s1_length(self.lng) *
  (@math.sin(self.lat.hi) - @math.sin(self.lat.lo)).abs()
}

///|
pub fn LatLngRect::contains_point(self : LatLngRect, point : Point3) -> Bool {
  let lat = @math.atan2(point.z, (point.x * point.x + point.y * point.y).sqrt())
  let longitude = @math.atan2(point.y, point.x)
  let longitude = if longitude == -3.141592653589793 {
    3.141592653589793
  } else {
    longitude
  }
  self.lat.lo <= lat &&
  lat <= self.lat.hi &&
  rect_s1_fast_contains(self.lng, longitude)
}

///|
pub fn LatLngRect::contains_latlng(self : LatLngRect, point : LatLng) -> Bool {
  let lat = point.lat * (3.141592653589793 / 180.0)
  let lng = point.lng * (3.141592653589793 / 180.0)
  self.lat.lo <= lat &&
  lat <= self.lat.hi &&
  rect_s1_fast_contains(
    self.lng,
    if lng == -3.141592653589793 {
      3.141592653589793
    } else {
      lng
    },
  )
}

///|
pub fn LatLngRect::contains_rect(self : LatLngRect, other : LatLngRect) -> Bool {
  (
    other.lat.is_empty() ||
    (self.lat.lo <= other.lat.lo && self.lat.hi >= other.lat.hi)
  ) &&
  rect_s1_contains_interval(self.lng, other.lng)
}

///|
pub fn LatLngRect::intersects_rect(
  self : LatLngRect,
  other : LatLngRect,
) -> Bool {
  self.lat.intersects(other.lat) && self.lng.intersects(other.lng)
}

///|
pub fn LatLngRect::union(self : LatLngRect, other : LatLngRect) -> LatLngRect {
  if self.is_empty() {
    return other
  }
  if other.is_empty() {
    return self
  }
  {
    lat: {
      lo: if self.lat.lo < other.lat.lo {
        self.lat.lo
      } else {
        other.lat.lo
      },
      hi: if self.lat.hi > other.lat.hi {
        self.lat.hi
      } else {
        other.lat.hi
      },
    },
    lng: rect_s1_union(self.lng, other.lng),
  }
}

///|
pub fn LatLngRect::intersection(
  self : LatLngRect,
  other : LatLngRect,
) -> LatLngRect {
  let lat : R1Interval = {
    lo: if self.lat.lo > other.lat.lo {
      self.lat.lo
    } else {
      other.lat.lo
    },
    hi: if self.lat.hi < other.lat.hi {
      self.lat.hi
    } else {
      other.lat.hi
    },
  }
  let lng = rect_s1_intersection(self.lng, other.lng)
  if lat.lo > lat.hi || lng.is_empty() {
    return LatLngRect::empty()
  }
  { lat, lng, }
}

///|
pub fn LatLngRect::rect_bound(self : LatLngRect) -> LatLngRect {
  self
}

///|
pub fn LatLngRect::lat_interval(self : LatLngRect) -> R1Interval {
  self.lat
}

///|
pub fn LatLngRect::lng_interval(self : LatLngRect) -> S1Interval {
  self.lng
}

///|
pub fn LatLngRect::contains_cell(self : LatLngRect, cell : Cell) -> Bool {
  self.contains_rect(cell.rect_bound())
}

///|
/// A conservative intersection test. Cell bounds include the curved edges,
/// poles and longitude wrap; overlapping bounds can still be a false positive.
pub fn LatLngRect::may_intersect_cell(self : LatLngRect, cell : Cell) -> Bool {
  self.intersects_rect(cell.rect_bound())
}

///|
fn rect_point(lat : Double, lng : Double) -> Point3 {
  let cos_lat = go_trig(lat, true)
  {
    x: go_trig(lng, true) * cos_lat,
    y: go_trig(lng, false) * cos_lat,
    z: go_trig(lat, false),
  }
}

///|
pub fn LatLngRect::cap_bound(self : LatLngRect) -> Cap {
  if self.is_empty() {
    return Cap::empty()
  }
  let pi = 3.141592653589793
  let south = self.lat.hi + self.lat.lo < 0.0
  let pole : Point3 = { x: 0.0, y: 0.0, z: if south { -1.0 } else { 1.0 }, }
  let angle = if south {
    pi / 2.0 + self.lat.hi
  } else {
    pi / 2.0 - self.lat.lo
  }
  let length = 2.0 * @math.sin(0.5 * angle)
  let pole_cap : Cap = { center_point: pole, chord: length * length, }
  if rect_wrap(self.lng.hi - self.lng.lo) >= 0.0 &&
    self.lng.hi - self.lng.lo <= pi {
    let lat = 0.5 * (self.lat.lo + self.lat.hi)
    let midpoint = 0.5 * (self.lng.lo + self.lng.hi)
    let lng = if self.lng.is_inverted() {
      if midpoint <= 0.0 {
        midpoint + pi
      } else {
        midpoint - pi
      }
    } else {
      midpoint
    }
    let center = rect_point(lat, lng)
    let first = cap_chord_distance(center, rect_point(self.lat.lo, self.lng.lo))
    let second = cap_chord_distance(
      center,
      rect_point(self.lat.hi, self.lng.hi),
    )
    let chord = if first > second { first } else { second }
    if chord < pole_cap.chord {
      return { center_point: center, chord, }
    }
  }
  pole_cap
}
