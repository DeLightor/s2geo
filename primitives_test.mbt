// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "angle conversion rejects nonfinite values" {
  let angle = match @s2geo.Angle::from_degrees(180.0) {
    Ok(x) => x
    Err(_) => abort("valid angle")
  }
  assert_true((angle.radians() - 3.141592653589793).abs() < 0.000000000000001)
  let nan = 0x7ff8000000000000UL.reinterpret_as_double()
  assert_true(@s2geo.Angle::from_radians(nan) is Err(_))
  assert_true(
    @s2geo.Angle::from_degrees(0x7ff0000000000000UL.reinterpret_as_double())
    is Err(_),
  )
}

///|
test "linear interval empty and endpoint intersection" {
  let a = match @s2geo.R1Interval::from_endpoints(-1.0, 2.0) {
    Ok(x) => x
    Err(_) => abort("valid")
  }
  let b = match @s2geo.R1Interval::from_endpoints(2.0, 4.0) {
    Ok(x) => x
    Err(_) => abort("valid")
  }
  assert_true(a.intersects(b))
  assert_eq(a.contains(0.0), Ok(true))
  assert_false(a.intersects(@s2geo.R1Interval::empty()))
  assert_true(
    a.contains(0x7ff0000000000000UL.reinterpret_as_double()) is Err(_),
  )
}

///|
test "circular interval handles date line and special full and empty" {
  let line = match @s2geo.S1Interval::from_endpoints(3.0, -3.0) {
    Ok(x) => x
    Err(_) => abort("valid")
  }
  assert_true(line.is_inverted())
  assert_eq(line.contains(3.141592653589793), Ok(true))
  assert_eq(line.contains(-3.141592653589793), Ok(true))
  assert_eq(line.contains(0.0), Ok(false))
  assert_false(line.intersects(@s2geo.S1Interval::empty()))
  assert_true(line.intersects(@s2geo.S1Interval::full()))
  assert_true(@s2geo.S1Interval::from_endpoints(-4.0, 0.0) is Err(_))
  assert_true(
    line.contains(0x7ff8000000000000UL.reinterpret_as_double()) is Err(_),
  )
}

///|
test "nonnegative angle rejects negative and nonfinite values" {
  assert_true(
    @s2geo.Angle::from_nonnegative_radians(-1.0)
    is Err(@s2geo.S2Error::InvalidInterval),
  )
  assert_true(
    @s2geo.Angle::from_nonnegative_radians(
      0x7ff8000000000000UL.reinterpret_as_double(),
    )
    is Err(@s2geo.S2Error::NonFinite),
  )
  assert_eq(
    @s2geo.Angle::from_nonnegative_radians(0.25).unwrap().radians(),
    0.25,
  )
}
