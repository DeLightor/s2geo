// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn emit(name : String, ids : Array[@s2geo.CellId]) -> Unit {
  println("{\"name\":\"\{name}\",\"cells\":[")
  for i in 0..<ids.length() {
    let vertices = @s2geo.Cell::from_cell_id(ids[i]).vertices_latlng()
    let mut row = "["
    for j in 0..<vertices.length() {
      if j > 0 {
        row = row + ","
      }
      let ll = vertices[j]
      row = row + "[\{ll.lat_degrees()},\{ll.lng_degrees()}]"
    }
    row = row + "]"
    if i + 1 < ids.length() {
      row = row + ","
    }
    println(row)
  }
  println("]}")
}

///|
fn main {
  let opts = @s2geo.CoverOptions::new(0, 8, 1, 16).unwrap()
  let coverer = @s2geo.RegionCoverer::new(
    opts,
    @s2geo.CoverageBudget::default(),
  )
  let rect = @s2geo.LatLngRect::from_center_size(
    @s2geo.LatLng::from_degrees(0.0, 180.0).unwrap(),
    @s2geo.Angle::from_degrees(50.0).unwrap(),
    @s2geo.Angle::from_degrees(20.0).unwrap(),
  )
  emit("s1", coverer.cover_rect(rect).unwrap().cell_ids())
  let c = @math.cos(45.0 * 0.017453292519943295)
  let cap = @s2geo.Cap::from_center_angle(
    @s2geo.Point3::new(c, @math.sin(45.0 * 0.017453292519943295), 0.0).unwrap(),
    @s2geo.Angle::from_nonnegative_radians(300.0 / 6371.0).unwrap(),
  ).unwrap()
  let opts2 = @s2geo.CoverOptions::new(0, 12, 1, 16).unwrap()
  let coverer2 = @s2geo.RegionCoverer::new(
    opts2,
    @s2geo.CoverageBudget::default(),
  )
  emit("s2", coverer2.cover_cap(cap).unwrap().cell_ids())
}
