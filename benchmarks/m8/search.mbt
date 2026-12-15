// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
struct Point {
  lat : Double
  lon : Double
  index : Int32
}

///|
fn vector(p : Point) -> (Double, Double, Double) {
  let scale = 3.141592653589793 / 180.0
  let lat = p.lat * scale
  let lon = p.lon * scale
  let c = @math.cos(lat)
  (c * @math.cos(lon), c * @math.sin(lon), @math.sin(lat))
}

///|
fn distance(a : Point, b : Point) -> Double {
  let (ax, ay, az) = vector(a)
  let (bx, by, bz) = vector(b)
  let x = ay * bz - az * by
  let y = az * bx - ax * bz
  let z = ax * by - ay * bx
  6371010.0 *
  @math.atan2((x * x + y * y + z * z).sqrt(), ax * bx + ay * by + az * bz)
}

///|
fn nearby(
  points : Array[Point],
  center : Point,
  radius : Double,
) -> Array[Int32] {
  let found = []
  for p in points {
    if distance(center, p) <= radius {
      found.push(p.index)
    }
  }
  found
}

///|
struct Entry {
  cell : UInt64
  point : Point
}

///|
fn build_index(points : Array[Point]) -> Array[Entry] {
  let entries = []
  for p in points {
    let ll = @s2geo.LatLng::from_degrees(p.lat, p.lon).unwrap()
    entries.push({ cell: @s2geo.CellId::from_lat_lng(ll).raw(), point: p, })
  }
  entries.sort_by((a, b) => a.cell.compare(b.cell))
  entries
}

///|
fn candidates(
  index : Array[Entry],
  center : Point,
  radius : Double,
  max_cells : Int32,
) -> Array[Point] {
  let (x, y, z) = vector(center)
  let position = @s2geo.Point3::new(x, y, z).unwrap()
  let pad = 1.0.max(radius * 0.001)
  let angle = @s2geo.Angle::from_nonnegative_radians((radius + pad) / 6371010.0).unwrap()
  let cap = @s2geo.Cap::from_center_angle(position, angle).unwrap()
  let coverer = @s2geo.RegionCoverer::new(
    @s2geo.CoverOptions::new(0, 20, 1, max_cells).unwrap(),
    @s2geo.CoverageBudget::default(),
  )
  let cells = coverer.cover_cap(cap).unwrap().cell_ids()
  let found = []
  for cell in cells {
    let mut lo = 0
    let mut hi = index.length()
    while lo < hi {
      let mid = (lo + hi) / 2
      if index[mid].cell < cell.range_min() {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    while lo < index.length() && index[lo].cell <= cell.range_max() {
      found.push(index[lo].point)
      lo = lo + 1
    }
  }
  found
}
