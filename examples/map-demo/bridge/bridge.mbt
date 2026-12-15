// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn cell_json(id : @s2geo.CellId) -> String {
  let mut hex = id.raw().to_string(radix=16)
  while hex.length() < 16 {
    hex = "0" + hex
  }
  let vertices = @s2geo.Cell::from_cell_id(id).vertices_latlng()
  let mut encoded = "["
  for i in 0..<vertices.length() {
    if i > 0 {
      encoded = encoded + ","
    }
    encoded = encoded +
      "[\{vertices[i].lat_degrees()},\{vertices[i].lng_degrees()}]"
  }
  encoded = encoded + "]"
  "{\"hex\":\"\{hex}\",\"token\":\"\{id.to_token()}\",\"face\":\{id.face()},\"level\":\{id.level()},\"vertices\":\{encoded}}"
}

///|
fn cells_json(ids : Array[@s2geo.CellId]) -> String {
  let mut out = "["
  for i in 0..<ids.length() {
    if i > 0 {
      out = out + ","
    }
    out = out + cell_json(ids[i])
  }
  out + "]"
}

///|
fn coverer(
  min : Int32,
  max : Int32,
  cells : Int32,
) -> Result[@s2geo.RegionCoverer, @s2geo.S2Error] {
  match @s2geo.CoverOptions::new(min, max, 1, cells) {
    Err(e) => Err(e)
    Ok(options) =>
      Ok(@s2geo.RegionCoverer::new(options, @s2geo.CoverageBudget::default()))
  }
}

///|
#export_name("point")
pub fn point(lat : Double, lng : Double, level : Int32) -> String {
  let ll = match @s2geo.LatLng::from_degrees(lat, lng) {
    Ok(p) => p
    Err(_) => return "{\"error\":\"Invalid coordinates\"}"
  }
  let leaf = @s2geo.CellId::from_lat_lng(ll)
  let parent = match leaf.parent(level) {
    Ok(id) => id
    Err(_) => return "{\"error\":\"Invalid inspection level\"}"
  }
  "{\"leaf\":\{cell_json(leaf)},\"parent\":\{cell_json(parent)},\"neighbors\":\{cells_json(parent.edge_neighbors())}}"
}

///|
#export_name("rectangle")
pub fn rectangle(
  south : Double,
  west : Double,
  north : Double,
  east : Double,
  min : Int32,
  max : Int32,
  cells : Int32,
) -> String {
  let rect = match @s2geo.LatLngRect::from_degrees(south, west, north, east) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Invalid rectangle bounds\"}"
  }
  let coverer = match coverer(min, max, cells) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Invalid cover parameters\"}"
  }
  let ids = match coverer.cover_rect(rect) {
    Ok(value) => value.cell_ids()
    Err(_) => return "{\"error\":\"Cover exceeded resource budget\"}"
  }
  "{\"valid\":\{rect.is_valid()},\"crosses_dateline\":\{rect.lng_interval().is_inverted()},\"cells\":\{cells_json(ids)}}"
}

///|
fn vector(lat : Double, lng : Double) -> (Double, Double, Double) {
  let scale = 3.141592653589793 / 180.0
  let phi = lat * scale
  let lambda = lng * scale
  let c = @math.cos(phi)
  (c * @math.cos(lambda), c * @math.sin(lambda), @math.sin(phi))
}

///|
fn distance(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> Double {
  let (ax, ay, az) = a
  let (bx, by, bz) = b
  let x = ay * bz - az * by
  let y = az * bx - ax * bz
  let z = ax * by - ay * bx
  6371010.0 *
  @math.atan2((x * x + y * y + z * z).sqrt(), ax * bx + ay * by + az * bz)
}

///|
priv struct PoiEntry {
  cell : UInt64
  lat : Double
  lng : Double
  index : Int32
}

///|
let poi_index : Array[PoiEntry] = []

///|
#export_name("index_pois")
pub fn index_pois(coordinates : FixedArray[Double]) -> String {
  if coordinates.length() % 2 != 0 || coordinates.length() == 0 {
    return "{\"error\":\"Expected coordinate pairs\"}"
  }
  let entries : Array[PoiEntry] = []
  for i in 0..<(coordinates.length() / 2) {
    let lat = coordinates[i * 2]
    let lng = coordinates[i * 2 + 1]
    let ll = match @s2geo.LatLng::from_degrees(lat, lng) {
      Ok(value) => value
      Err(_) => return "{\"error\":\"Invalid coordinates\"}"
    }
    entries.push({
      cell: @s2geo.CellId::from_lat_lng(ll).raw(),
      lat,
      lng,
      index: i,
    })
  }
  entries.sort_by((a, b) => a.cell.compare(b.cell))
  poi_index.clear()
  for entry in entries {
    poi_index.push(entry)
  }
  "{\"count\":\{poi_index.length()}}"
}

///|
#export_name("query_pois")
pub fn query_pois(lat : Double, lng : Double, radius : Double) -> String {
  let center = match @s2geo.LatLng::from_degrees(lat, lng) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Invalid center coordinates\"}"
  }
  if radius.is_nan() || radius.is_inf() || radius < 0.0 || radius > 20000000.0 {
    return "{\"error\":\"Invalid radius\"}"
  }
  let v = vector(center.lat_degrees(), center.lng_degrees())
  let (x, y, z) = v
  let p = @s2geo.Point3::new(x, y, z).unwrap()
  let angle = @s2geo.Angle::from_nonnegative_radians(
    (radius + 1.0.max(radius * 0.001)) / 6371010.0,
  ).unwrap()
  let cap = @s2geo.Cap::from_center_angle(p, angle).unwrap()
  let cover = coverer(0, 20, 8).unwrap()
  let cells = match cover.cover_cap(cap) {
    Ok(value) => value.cell_ids()
    Err(_) => return "{\"error\":\"Cover exceeded resource budget\"}"
  }
  let mut candidate_json = "["
  let mut hit_json = "["
  let mut candidates = 0
  let mut hits = 0
  for cell in cells {
    let mut lo = 0
    let mut hi = poi_index.length()
    while lo < hi {
      let mid = (lo + hi) / 2
      if poi_index[mid].cell < cell.range_min() {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    while lo < poi_index.length() && poi_index[lo].cell <= cell.range_max() {
      let entry = poi_index[lo]
      if candidates > 0 {
        candidate_json = candidate_json + ","
      }
      candidate_json = candidate_json + "\{entry.index}"
      candidates = candidates + 1
      let metres = distance(v, vector(entry.lat, entry.lng))
      if metres <= radius {
        if hits > 0 {
          hit_json = hit_json + ","
        }
        hit_json = hit_json +
          "{\"index\":\{entry.index},\"distance_m\":\{metres}}"
        hits = hits + 1
      }
      lo = lo + 1
    }
  }
  "{\"cells\":\{cells_json(cells)},\"candidates\":\{candidate_json}],\"hits\":\{hit_json}],\"false_positives\":\{candidates - hits}}"
}

///|
#export_name("radius_search")
pub fn radius_search(
  lat : Double,
  lng : Double,
  radius : Double,
  min : Int32,
  max : Int32,
  cells : Int32,
) -> String {
  let center = match @s2geo.LatLng::from_degrees(lat, lng) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Invalid center coordinates\"}"
  }
  if radius.is_nan() || radius.is_inf() || radius < 0.0 || radius > 20000000.0 {
    return "{\"error\":\"Radius must be between 0 and 20000000 metres\"}"
  }
  let v = vector(center.lat_degrees(), center.lng_degrees())
  let (x, y, z) = v
  let center_point = @s2geo.Point3::new(x, y, z).unwrap()
  let angle = @s2geo.Angle::from_nonnegative_radians(radius / 6371010.0).unwrap()
  let cap = @s2geo.Cap::from_center_angle(center_point, angle).unwrap()
  let coverer = match coverer(min, max, cells) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Invalid cover parameters\"}"
  }
  let covering = match coverer.cover_cap(cap) {
    Ok(value) => value
    Err(_) => return "{\"error\":\"Cover exceeded resource budget\"}"
  }
  let ids = covering.cell_ids()
  let union = covering.normalized()
  // Fixed synthetic coordinates only; none are sourced from a map dataset.
  let samples = [
    (0.0, 0.0),
    (0.01, 0.01),
    (-0.02, 0.03),
    (0.2, -0.2),
    (1.0, 1.0),
    (37.77, -122.42),
    (37.78, -122.40),
    (40.71, -74.00),
    (51.50, -0.12),
    (35.68, 139.69),
    (-33.86, 151.21),
    (24.0, 118.0),
    (-17.0, 179.8),
    (-17.0, -179.8),
    (-16.99, 179.81),
    (48.86, 2.35),
    (19.43, -99.13),
    (64.15, -21.94),
    (-23.55, -46.63),
    (28.61, 77.20),
  ]
  let mut output = "["
  let mut candidates = 0
  let mut hits = 0
  let mut false_positives = 0
  let mut missed = 0
  for i in 0..<samples.length() {
    let (plat, plng) = samples[i]
    let p = @s2geo.LatLng::from_degrees(plat, plng).unwrap()
    let candidate = union.contains_cell_id(@s2geo.CellId::from_lat_lng(p))
    let d = distance(v, vector(plat, plng))
    let exact = d <= radius
    let hit = candidate && exact
    if candidate {
      candidates = candidates + 1
    }
    if hit {
      hits = hits + 1
    }
    if candidate && !exact {
      false_positives = false_positives + 1
    }
    if exact && !candidate {
      missed = missed + 1
    }
    if i > 0 {
      output = output + ","
    }
    output = output +
      "{\"lat\":\{plat},\"lng\":\{plng},\"candidate\":\{candidate},\"hit\":\{hit},\"distance_m\":\{d}}"
  }
  output = output + "]"
  "{\"valid\":true,\"cells\":\{cells_json(ids)},\"points\":\{output},\"candidates\":\{candidates},\"hits\":\{hits},\"false_positives\":\{false_positives},\"missed\":\{missed}}"
}
