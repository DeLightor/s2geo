// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "software fma rounds cancellation underflow and overflow once" {
  let cases : Array[(UInt64, UInt64, UInt64, UInt64)] = [
    (
      0x3ff0000000000001UL, 0x3feffffffffffffeUL, 0xbff0000000000000UL, 0xb970000000000000UL,
    ),
    (
      0x0000000000000001UL, 0x3fe0000000000000UL, 0x0000000000000001UL, 0x0000000000000002UL,
    ),
    (
      0x7fefffffffffffffUL, 0x4000000000000000UL, 0xffefffffffffffffUL, 0x7fefffffffffffffUL,
    ),
    (
      0x0000000000000001UL, 0x3fe0000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
    ),
  ]
  for (a, b, c, expected) in cases {
    assert_eq(
      go_fma(
        a.reinterpret_as_double(),
        b.reinterpret_as_double(),
        c.reinterpret_as_double(),
      ).reinterpret_as_uint64(),
      expected,
    )
  }
}
