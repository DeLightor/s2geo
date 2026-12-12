// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn main {
  let args = @env.args()
  let kind = args[1]
  let n = if kind == "cover_cap" || kind == "cover_rect" {
    1000
  } else if kind == "normalize" || kind == "set_ops" {
    10000
  } else {
    100000
  }
  let ll = @s2geo.LatLng::from_degrees(37.7, -122.4).unwrap()
  let id = @s2geo.CellId::from_lat_lng(ll)
  let parent = id.parent(12).unwrap()
  let neighbors = parent.edge_neighbors()
  let ids = [parent, neighbors[0], neighbors[1], parent, id]
  let a = @s2geo.NormalizedCellUnion::normalize(ids)
  let b = @s2geo.NormalizedCellUnion::normalize([neighbors[1], neighbors[2], id])
  let center = @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()
  let cap = @s2geo.Cap::from_center_angle(
    center,
    @s2geo.Angle::from_degrees(3.0).unwrap(),
  ).unwrap()
  let rect = @s2geo.LatLngRect::from_center_size(
    ll,
    @s2geo.Angle::from_degrees(6.0).unwrap(),
    @s2geo.Angle::from_degrees(8.0).unwrap(),
  )
  let coverer = @s2geo.RegionCoverer::new(
    @s2geo.CoverOptions::new(0, 12, 1, 16).unwrap(),
    @s2geo.CoverageBudget::default(),
  )
  let mut checksum = 0UL
  for i in 0..<n {
    match kind {
      "latlng" => {
        let p = @s2geo.LatLng::from_degrees(
          (i % 170).to_double() - 85.0,
          (i % 350).to_double() - 175.0,
        ).unwrap()
        checksum = checksum ^ @s2geo.CellId::from_lat_lng(p).raw()
      }
      "token_parent_neighbors" => {
        let p = if i % 2 == 0 { parent } else { neighbors[0] }
        let token = p.to_token()
        let parsed = @s2geo.CellId::from_token(token).unwrap()
        checksum = checksum ^
          parsed.parent(8).unwrap().edge_neighbors()[i % 4].raw()
      }
      "normalize" =>
        checksum = checksum +
          @s2geo.NormalizedCellUnion::normalize(ids).len().to_uint64()
      "set_ops" =>
        checksum = checksum +
          (a.difference(b).len() + a.intersection(b).len()).to_uint64()
      "cover_cap" =>
        checksum = checksum +
          coverer.cover_cap(cap).unwrap().cell_ids().length().to_uint64()
      "cover_rect" =>
        checksum = checksum +
          coverer.cover_rect(rect).unwrap().cell_ids().length().to_uint64()
      _ => abort("unknown benchmark")
    }
  }
  println("\{kind} \{n} \{checksum}")
}
