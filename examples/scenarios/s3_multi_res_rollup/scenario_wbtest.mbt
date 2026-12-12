// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "rollup conserves weights and union algebra matches individual events" {
  let (conserved, identities, total, _, _) = run_s3()
  assert_true(conserved)
  assert_true(identities)
  assert_eq(total, 15000)
}
