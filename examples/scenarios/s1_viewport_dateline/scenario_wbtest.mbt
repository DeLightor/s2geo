// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "dateline and polar points survive both constrained covers" {
  let (false_negatives, normal_count, extreme_count, valid, _) = run_s1()
  assert_eq(false_negatives, 0)
  assert_true(normal_count > 0)
  assert_true(extreme_count > 4)
  assert_true(valid)
}
