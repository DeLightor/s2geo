// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
pub struct Sample {
  index : Int32
  ll : @s2geo.LatLng
  id : @s2geo.CellId
}

///|
pub fn point(index : Int32, lat : Double, lng : Double) -> Sample {
  let ll = @s2geo.LatLng::from_degrees(lat, lng).unwrap()
  { index, ll, id: @s2geo.CellId::from_lat_lng(ll), }
}

///|
pub fn synthetic(count : Int32, seed : UInt32) -> Array[Sample] {
  let samples = []
  let mut state = seed
  for i in 0..<count {
    state = state * 1664525U + 1013904223U
    let lat = state.to_double() / 4294967295.0 * 180.0 - 90.0
    state = state * 1664525U + 1013904223U
    let lng = state.to_double() / 4294967295.0 * 360.0 - 180.0
    samples.push(point(i, lat, lng))
  }
  samples
}

///|
pub fn candidates(
  points : Array[Sample],
  cells : Array[@s2geo.CellId],
) -> Array[Sample] {
  let hits = []
  for cell in cells {
    let mut lo = 0
    let mut hi = points.length()
    while lo < hi {
      let mid = (lo + hi) / 2
      if points[mid].id.raw() < cell.range_min() {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    while lo < points.length() && points[lo].id.raw() <= cell.range_max() {
      hits.push(points[lo])
      lo = lo + 1
    }
  }
  hits
}

///|
pub fn hex(id : @s2geo.CellId) -> String {
  let mut value = id.raw().to_string(radix=16)
  while value.length() < 16 {
    value = "0" + value
  }
  value
}

///|
pub fn valid_cover(
  cells : Array[@s2geo.CellId],
  min : Int32,
  max : Int32,
) -> Bool {
  for i in 0..<cells.length() {
    if cells[i].level() < min || cells[i].level() > max {
      return false
    }
    if i > 0 && cells[i - 1].range_max() >= cells[i].range_min() {
      return false
    }
  }
  true
}
