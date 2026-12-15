// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "paired trigonometry preserves individual results including signed zero" {
  let values : Array[Double] = [
    -3.141592653589793, -2.3, -1.5707963267948966, -0.1, -0.0, 0.0, 0.1, 1.5707963267948966,
    2.3, 3.141592653589793,
  ]
  for i in 0..<10001 {
    values.push((i.to_double() - 5000.0) * (3.141592653589793 / 5000.0))
  }
  for x in values {
    let (s, c) = go_sincos(x)
    assert_eq(
      s.reinterpret_as_uint64(),
      go_trig(x, false).reinterpret_as_uint64(),
    )
    assert_eq(
      c.reinterpret_as_uint64(),
      go_trig(x, true).reinterpret_as_uint64(),
    )
  }
}
