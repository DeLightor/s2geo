// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "radius queries match full scan and reject invalid radius" {
  let (missed, matched, invalid, _, _) = run_s2()
  assert_eq(missed.length(), 0)
  assert_true(matched)
  assert_true(invalid)
}
