// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "lat lng maps polar dateline and city fixtures to S2 leaves" {
  let fixtures : Array[(Double, Double, UInt64)] = [
    (0.0, 0.0, 0x1000000000000001UL),
    (90.0, 0.0, 0x5000000000000001UL),
    (0.0, 180.0, 0x6fffffffffffffffUL),
    (37.7749, -122.4194, 0x8085809e8e8d8c61UL),
    (-90.0, 0.0, 0xb000000000000001UL),
  ]
  for (lat, lng, expected) in fixtures {
    let ll = match @s2geo.LatLng::from_degrees(lat, lng) {
      Ok(ll) => ll
      Err(_) => abort("valid coordinates rejected")
    }
    assert_eq(@s2geo.CellId::from_lat_lng(ll).raw(), expected)
  }
}

///|
test "coordinates reject invalid latitude longitude and zero vectors" {
  assert_true(@s2geo.LatLng::from_degrees(90.001, 0.0) is Err(_))
  assert_true(@s2geo.LatLng::from_degrees(0.0, -180.001) is Err(_))
  assert_true(@s2geo.Point3::new(0.0, 0.0, 0.0) is Err(_))
  assert_true(@s2geo.CellId::from_face_ij(6, 0, 0) is Err(_))
  assert_true(@s2geo.CellId::from_face_ij(0, -1, 0) is Err(_))
  assert_true(@s2geo.CellId::from_face_ij(0, 1073741824, 0) is Err(_))
}

///|
test "cell centers invert geometry at faces and a city leaf" {
  let root = match @s2geo.CellId::from_face(0) {
    Ok(id) => id
    Err(_) => abort("face rejected")
  }
  let p = root.to_point()
  assert_eq(p.x(), 1.0)
  assert_eq(p.y(), 0.0)
  assert_eq(p.z(), 0.0)
  let city = match @s2geo.CellId::from_raw(0x8085809e8e8d8c61UL) {
    Ok(id) => id
    Err(_) => abort("cell rejected")
  }
  let ll = city.to_lat_lng()
  assert_true((ll.lat_degrees() - 37.77490002131812).abs() < 1.0e-10)
  assert_true((ll.lng_degrees() - -122.41940000668075).abs() < 1.0e-10)
}

///|
test "nonfinite inputs are rejected before projection" {
  let nan = 0x7ff8000000000000UL.reinterpret_as_double()
  let inf = 0x7ff0000000000000UL.reinterpret_as_double()
  assert_true(@s2geo.Point3::new(nan, 1.0, 1.0) is Err(_))
  assert_true(@s2geo.Point3::new(1.0, inf, 1.0) is Err(_))
  assert_true(@s2geo.LatLng::from_degrees(nan, 0.0) is Err(_))
  assert_true(@s2geo.LatLng::from_degrees(0.0, inf) is Err(_))
}

///|
test "face corner regression retains Go leaf across backends" {
  let ll = match @s2geo.LatLng::from_degrees(35.264389682754654, 45.0) {
    Ok(value) => value
    Err(_) => abort("valid face corner rejected")
  }
  assert_eq(@s2geo.CellId::from_lat_lng(ll).raw(), 0x4000000000000001UL)
}
