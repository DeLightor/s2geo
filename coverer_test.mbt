// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
test "coverer respects constrained levels and keeps full coverage" {
  let options = @s2geo.CoverOptions::new(2, 4, 2, 1).unwrap()
  let coverer = @s2geo.RegionCoverer::new(
    options,
    @s2geo.CoverageBudget::default(),
  )
  let covering = coverer.cover_cap(@s2geo.Cap::full()).unwrap()
  let ids = covering.cell_ids()
  assert_true(ids.length() > 1)
  for id in ids {
    assert_true(id.level() >= 2 && id.level() <= 4)
    assert_eq((id.level() - 2) % 2, 0)
  }
  assert_true(covering.normalized().is_empty() == false)
  for face in 0..<6 {
    assert_true(
      covering
      .normalized()
      .contains_cell_id(@s2geo.CellId::from_face(face).unwrap()),
    )
  }
}

///|
test "coverer reports invalid options and exhausted budgets" {
  assert_true(@s2geo.CoverOptions::new(3, 2, 1, 8) is Err(_))
  let options = @s2geo.CoverOptions::new(2, 4, 1, 8).unwrap()
  let budget = @s2geo.CoverageBudget::new(4, 10, 10).unwrap()
  let coverer = @s2geo.RegionCoverer::new(options, budget)
  assert_true(
    coverer.cover_cap(@s2geo.Cap::full()) is Err(@s2geo.S2Error::ResourceLimit),
  )
  let empty = @s2geo.RegionCoverer::new(
      options,
      @s2geo.CoverageBudget::default(),
    )
    .cover_rect(@s2geo.LatLngRect::empty())
    .unwrap()
  assert_eq(empty.cell_ids().length(), 0)
}

///|
test "coverer refines a point within the soft cell target" {
  let options = @s2geo.CoverOptions::new(0, 8, 1, 8).unwrap()
  let coverer = @s2geo.RegionCoverer::new(
    options,
    @s2geo.CoverageBudget::default(),
  )
  let point = @s2geo.Point3::new(1.0, 0.0, 0.0).unwrap()
  let ids = coverer
    .cover_cap(@s2geo.Cap::from_point(point).unwrap())
    .unwrap()
    .cell_ids()
  assert_true(ids.length() <= 8)
  for id in ids {
    assert_true(id.level() > 0)
  }
}

///|
test "coverer hard limits fail without returning a partial covering" {
  let options = @s2geo.CoverOptions::new(2, 2, 1, 1).unwrap()
  let region = @s2geo.Cap::full()
  let candidate_limit = @s2geo.CoverageBudget::new(10, 1000, 10000).unwrap()
  let output_limit = @s2geo.CoverageBudget::new(1000, 10, 10000).unwrap()
  let step_limit = @s2geo.CoverageBudget::new(1000, 1000, 10).unwrap()
  assert_true(
    @s2geo.RegionCoverer::new(options, candidate_limit).cover_cap(region)
    is Err(@s2geo.S2Error::ResourceLimit),
  )
  assert_true(
    @s2geo.RegionCoverer::new(options, output_limit).cover_cap(region)
    is Err(@s2geo.S2Error::ResourceLimit),
  )
  assert_true(
    @s2geo.RegionCoverer::new(options, step_limit).cover_cap(region)
    is Err(@s2geo.S2Error::ResourceLimit),
  )
}

///|
test "low-level cell vertices and centers survive point cap intersection" {
  for face in 0..<6 {
    let root = @s2geo.CellId::from_face(face).unwrap()
    for id in root.descendants(3, 64).unwrap() {
      let cell = @s2geo.Cell::from_cell_id(id)
      let points = cell.vertices()
      points.push(cell.center())
      for point in points {
        let cap = @s2geo.Cap::from_point(point).unwrap()
        assert_true(cap.contains_point(point))
        assert_true(cap.may_intersect_cell(cell))
      }
    }
  }
}

///|
test "normalized union converts to constrained covering with budget" {
  let root = @s2geo.CellId::from_face(0).unwrap()
  let union = @s2geo.NormalizedCellUnion::from_cell_ids([root])
  let opts = @s2geo.CoverOptions::new(2, 5, 2, 1).unwrap()
  let converted = union
    .to_constrained(opts, @s2geo.CoverageBudget::default())
    .unwrap()
  assert_eq(converted.cell_ids().length(), 16)
  for id in converted.cell_ids() {
    assert_eq(id.level(), 2)
  }
  assert_true(converted.normalized().contains_cell_id(root))
  let tiny = @s2geo.CoverageBudget::new(100, 15, 1000).unwrap()
  assert_true(
    union.to_constrained(opts, tiny) is Err(@s2geo.S2Error::ResourceLimit),
  )
  let fine = root.descendants(6, 4096).unwrap()[7]
  let fine_union = @s2geo.NormalizedCellUnion::from_cell_ids([fine])
  let coarse = fine_union
    .to_constrained(opts, @s2geo.CoverageBudget::default())
    .unwrap()
  assert_eq(coarse.cell_ids().length(), 1)
  assert_eq(coarse.cell_ids()[0].level(), 4)
  assert_true(coarse.cell_ids()[0].contains(fine))
}
