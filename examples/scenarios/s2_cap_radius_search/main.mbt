// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn cap_for(
  lat : Double,
  lng : Double,
  radius : Double,
) -> Result[@s2geo.Cap, @s2geo.S2Error] {
  let angle = match @s2geo.Angle::from_nonnegative_radians(radius / 6371.0) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let rad = 0.017453292519943295
  let phi = lat * rad
  let lam = lng * rad
  let p = @s2geo.Point3::new(
    @math.cos(phi) * @math.cos(lam),
    @math.cos(phi) * @math.sin(lam),
    @math.sin(phi),
  ).unwrap()
  @s2geo.Cap::from_center_angle(p, angle)
}

///|
fn distance(a : @s2geo.LatLng, b : @s2geo.LatLng) -> Double {
  let rad = 0.017453292519943295
  let p = a.lat_degrees() * rad
  let q = b.lat_degrees() * rad
  let dlat = (q - p) / 2.0
  let dlng = (b.lng_degrees() - a.lng_degrees()) * rad / 2.0
  let h = @math.sin(dlat) * @math.sin(dlat) +
    @math.cos(p) * @math.cos(q) * @math.sin(dlng) * @math.sin(dlng)
  12742.0 * @math.asin(h.min(1.0).sqrt())
}

///|
fn ranked(
  points : Array[@common.Sample],
  center : @s2geo.LatLng,
  radius : Double,
) -> Array[(Double, Int32)] {
  let found = []
  for p in points {
    let d = distance(center, p.ll)
    if d <= radius {
      found.push((d, p.index))
    }
  }
  found.sort_by(fn(a, b) {
    if a.0 < b.0 {
      -1
    } else if a.0 > b.0 {
      1
    } else {
      a.1.compare(b.1)
    }
  })
  found
}

///|
fn run_s2() -> (Array[Int32], Bool, Bool, Int32, @s2geo.CellId) {
  let radius = 300.0
  let centers = [(0.0, 0.0), (0.0, 45.0), (85.0, 40.0)]
  let points = @common.synthetic(1991, 20261212U)
  let mut index = 1991
  for (lat, lng) in centers {
    for r in [0.0, radius - 0.1, radius + 0.1] {
      points.push(
        @common.point(index, lat + r / 6371.0 / 0.017453292519943295, lng),
      )
      index = index + 1
    }
  }
  points.sort_by_key(fn(p) { p.id.raw() })
  let missed : Array[Int32] = []
  let mut same = true
  let mut count = 0
  let mut example = points[0].id
  for (lat, lng) in centers {
    let center = @s2geo.LatLng::from_degrees(lat, lng).unwrap()
    let cap = cap_for(lat, lng, radius).unwrap()
    let coverer = @s2geo.RegionCoverer::new(
      @s2geo.CoverOptions::new(0, 12, 1, 16).unwrap(),
      @s2geo.CoverageBudget::default(),
    )
    let cells = coverer.cover_cap(cap).unwrap().cell_ids()
    example = cells[0]
    let truth = ranked(points, center, radius)
    let result = ranked(@common.candidates(points, cells), center, radius)
    count = count + result.length()
    let found = Array::make(2000, false)
    for (_, id) in result {
      found[id] = true
    }
    for (_, id) in truth {
      if !found[id] {
        missed.push(id)
      }
    }
    let k = truth.length().min(10)
    if result.length() < k {
      same = false
    } else {
      for i in 0..<k {
        if result[i].1 != truth[i].1 {
          same = false
        }
      }
    }
  }
  let invalid = cap_for(0.0, 0.0, -1.0) is Err(@s2geo.S2Error::InvalidInterval) &&
    cap_for(0.0, 0.0, 0x7ff8000000000000UL.reinterpret_as_double())
    is Err(@s2geo.S2Error::NonFinite)
  (missed, same, invalid, count, example)
}

///|
fn main {
  let (missed, same, invalid, count, example) = run_s2()
  let ok = missed.length() == 0 && same && invalid
  let hex = @common.hex(example)
  let token = example.to_token()
  if @env.args().contains("--json") {
    let mut ids = "["
    for i in 0..<missed.length() {
      if i > 0 {
        ids = ids + ","
      }
      ids = ids + missed[i].to_string()
    }
    ids = ids + "]"
    println(
      "{\"missed_ids\":\{ids},\"top_k_matches\":\{same},\"invalid_rejected\":\{invalid},\"matches\":\{count},\"cell_id_hex\":\"\{hex}\",\"token\":\"\{token}\"}",
    )
  } else {
    println("S2: spherical radius search")
    println("Inputs: 2000 fixed POIs")
    println("Queries: equator, face edge, polar")
    println("Radius: 300 km; boundary offsets: 0.1 km")
    println("Matches: \{count}")
    println("Top-10 agrees with full scan: \{same}")
    println("Invalid radius rejected: \{invalid}")
    println("Missed IDs: \{missed.length()}; example \{hex} (token \{token})")
    if ok {
      println("[PASS]")
    } else {
      println("[FAIL]")
      @env.exit(1)
    }
  }
  if !ok {
    @env.exit(1)
  }
}
