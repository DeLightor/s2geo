// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn run_s1() -> (Int32, Int32, Int32, Bool, @s2geo.CellId) {
  let points = @common.synthetic(1000, 20261212U)
  let edge = [
    (-25.0, 170.0),
    (-25.0, -170.0),
    (25.0, 170.0),
    (25.0, -170.0),
    (0.0, 180.0),
    (0.0, -180.0),
    (0.0, 169.999),
    (0.0, -169.999),
    (25.001, 180.0),
    (-25.001, 180.0),
    (78.0, 0.0),
    (78.0, 180.0),
    (90.0, 0.0),
    (90.0, -180.0),
    (77.999, 0.0),
    (78.001, 90.0),
    (89.999, -90.0),
    (80.0, 179.999),
    (80.0, -179.999),
    (0.0, 0.0),
  ]
  for i in 0..<edge.length() {
    let (lat, lng) = edge[i]
    points.push(@common.point(1000 + i, lat, lng))
  }
  points.sort_by_key(fn(p) { p.id.raw() })
  let a = @s2geo.LatLngRect::from_center_size(
    @s2geo.LatLng::from_degrees(0.0, 180.0).unwrap(),
    @s2geo.Angle::from_degrees(50.0).unwrap(),
    @s2geo.Angle::from_degrees(20.0).unwrap(),
  )
  let b = @s2geo.LatLngRect::from_center_size(
    @s2geo.LatLng::from_degrees(84.0, 0.0).unwrap(),
    @s2geo.Angle::from_degrees(12.0).unwrap(),
    @s2geo.Angle::from_degrees(360.0).unwrap(),
  )
  let mut misses = 0
  let mut normal = 0
  let mut extreme = 0
  let mut valid = true
  let mut example = @s2geo.CellId::from_face(0).unwrap()
  for rect in [a, b] {
    for mode in 0..<2 {
      let min = if mode == 0 { 0 } else { 6 }
      let max = if mode == 0 { 8 } else { 6 }
      let limit = if mode == 0 { 16 } else { 4 }
      let coverer = @s2geo.RegionCoverer::new(
        @s2geo.CoverOptions::new(min, max, 1, limit).unwrap(),
        @s2geo.CoverageBudget::default(),
      )
      let cells = coverer.cover_rect(rect).unwrap().cell_ids()
      if mode == 0 {
        normal = normal + cells.length()
      } else {
        extreme = extreme + cells.length()
      }
      valid = valid && @common.valid_cover(cells, min, max)
      example = cells[0]
      let found = Array::make(1020, false)
      for p in @common.candidates(points, cells) {
        if rect.contains_latlng(p.ll) {
          found[p.index] = true
        }
      }
      for p in points {
        if rect.contains_latlng(p.ll) && !found[p.index] {
          misses = misses + 1
        }
      }
    }
  }
  (misses, normal, extreme, valid, example)
}

///|
fn main {
  let (misses, normal, extreme, valid, example) = run_s1()
  let ok = misses == 0 && valid && extreme > 8
  let hex = @common.hex(example)
  let token = example.to_token()
  if @env.args().contains("--json") {
    println(
      "{\"false_negatives\":\{misses},\"valid_cover\":\{valid},\"normal_cells\":\{normal},\"extreme_cells\":\{extreme},\"cell_id_hex\":\"\{hex}\",\"token\":\"\{token}\"}",
    )
  } else {
    println("S1: viewport filtering")
    println("Inputs: 1020 fixed points")
    println("Windows: dateline and Arctic")
    println("Normal cover cells: \{normal}")
    println("Min level 6, max cells 4: \{extreme} cells")
    println("Ordered, disjoint, level-valid: \{valid}")
    println("False negatives: \{misses}")
    println("Example: \{hex} (token \{token})")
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
