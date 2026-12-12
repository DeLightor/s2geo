// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
#derive(Eq, Debug)
pub struct CoverOptions {
  priv min_level : Int32
  priv max_level : Int32
  priv level_mod : Int32
  priv max_cells : Int32
}

///|
pub fn CoverOptions::new(
  min_level : Int32,
  max_level : Int32,
  level_mod : Int32,
  max_cells : Int32,
) -> Result[CoverOptions, S2Error] {
  if min_level < 0 ||
    max_level > 30 ||
    min_level > max_level ||
    level_mod < 1 ||
    level_mod > 3 ||
    max_cells < 1 {
    return Err(InvalidCoverOptions)
  }
  Ok({ min_level, max_level, level_mod, max_cells, })
}

///|
#derive(Eq, Debug)
pub struct CoverageBudget {
  priv max_candidates : Int32
  priv max_output : Int32
  priv max_steps : Int32
}

///|
pub fn CoverageBudget::new(
  max_candidates : Int32,
  max_output : Int32,
  max_steps : Int32,
) -> Result[CoverageBudget, S2Error] {
  if max_candidates < 1 || max_output < 1 || max_steps < 1 {
    return Err(InvalidCoverOptions)
  }
  Ok({ max_candidates, max_output, max_steps, })
}

///|
pub fn CoverageBudget::default() -> CoverageBudget {
  { max_candidates: 100000, max_output: 100000, max_steps: 1000000, }
}

///|
#derive(Eq, Debug)
pub struct ConstrainedCovering {
  priv ids : Array[CellId]
}

///|
pub fn ConstrainedCovering::cell_ids(
  self : ConstrainedCovering,
) -> Array[CellId] {
  let result : Array[CellId] = []
  for id in self.ids {
    result.push(id)
  }
  result
}

///|
pub fn ConstrainedCovering::normalized(
  self : ConstrainedCovering,
) -> NormalizedCellUnion {
  NormalizedCellUnion::from_cell_ids(self.ids)
}

///|
/// Convert a union to allowed levels, coarsening where necessary and
/// expanding merged cells when the minimum or modulus requires it.
pub fn NormalizedCellUnion::to_constrained(
  self : NormalizedCellUnion,
  options : CoverOptions,
  budget : CoverageBudget,
) -> Result[ConstrainedCovering, S2Error] {
  let count = self.ids.length()
  if count > budget.max_candidates || count > budget.max_steps {
    return Err(ResourceLimit)
  }
  let rounded : Array[CellId] = []
  let max_legal = options.max_level -
    (options.max_level - options.min_level) % options.level_mod
  for id in self.ids {
    let level = id.level()
    let capped = if level > max_legal { max_legal } else { level }
    let target = if capped >= options.min_level {
      capped - (capped - options.min_level) % options.level_mod
    } else {
      capped
    }
    rounded.push(id.parent(target).unwrap())
  }
  let normalized = NormalizedCellUnion::from_cell_ids(rounded)
  let output : Array[CellId] = []
  let mut remaining_candidates = budget.max_candidates - count
  let mut remaining_steps = budget.max_steps - count
  for id in normalized.ids {
    let level = id.level()
    let mut target = if level < options.min_level {
      options.min_level
    } else {
      level
    }
    let remainder = (target - options.min_level) % options.level_mod
    if remainder != 0 {
      target = target + options.level_mod - remainder
    }
    let remaining_output = budget.max_output - output.length()
    let limit = if remaining_candidates < remaining_steps {
      remaining_candidates
    } else {
      remaining_steps
    }
    let limit = if limit < remaining_output { limit } else { remaining_output }
    let expanded = match id.descendants(target, limit) {
      Ok(ids) => ids
      Err(error) => return Err(error)
    }
    remaining_candidates = remaining_candidates - expanded.length()
    remaining_steps = remaining_steps - expanded.length()
    for child in expanded {
      output.push(child)
    }
  }
  Ok({ ids: output, })
}

///|
#derive(Eq, Debug)
pub struct RegionCoverer {
  priv options : CoverOptions
  priv budget : CoverageBudget
}

///|
pub fn RegionCoverer::new(
  options : CoverOptions,
  budget : CoverageBudget,
) -> RegionCoverer {
  { options, budget, }
}

///|
fn RegionCoverer::cover(
  self : RegionCoverer,
  intersects : (Cell) -> Bool,
  contains : (Cell) -> Bool,
) -> Result[ConstrainedCovering, S2Error] {
  let pending : Array[CellId] = []
  let mut candidates = 0
  let mut steps = 0
  for face in 0..<6 {
    if candidates >= self.budget.max_candidates ||
      steps >= self.budget.max_steps {
      return Err(ResourceLimit)
    }
    candidates = candidates + 1
    steps = steps + 1
    let id = CellId::from_face(face).unwrap()
    if intersects(Cell::from_cell_id(id)) {
      pending.push(id)
    }
  }
  let output : Array[CellId] = []
  let mut index = 0
  while index < pending.length() {
    if steps >= self.budget.max_steps {
      return Err(ResourceLimit)
    }
    steps = steps + 1
    let id = pending[index]
    index = index + 1
    let cell = Cell::from_cell_id(id)
    let level = id.level()
    let legal = level >= self.options.min_level &&
      (level - self.options.min_level) % self.options.level_mod == 0
    let max_legal = self.options.max_level -
      (self.options.max_level - self.options.min_level) % self.options.level_mod
    let must_split = !legal
    let can_split = level < max_legal
    let active = pending.length() - index
    if can_split && (must_split || !contains(cell)) {
      if candidates > self.budget.max_candidates - 4 ||
        steps > self.budget.max_steps - 4 {
        return Err(ResourceLimit)
      }
      let accepted : Array[CellId] = []
      for child in id.children().unwrap() {
        candidates = candidates + 1
        steps = steps + 1
        if intersects(Cell::from_cell_id(child)) {
          accepted.push(child)
        }
      }
      if must_split ||
        output.length() + active + accepted.length() <= self.options.max_cells {
        for child in accepted {
          pending.push(child)
        }
        continue
      }
    }
    if output.length() >= self.budget.max_output {
      return Err(ResourceLimit)
    }
    output.push(id)
  }
  output.sort_by((a, b) => a.raw().compare(b.raw()))
  Ok({ ids: output, })
}

///|
pub fn RegionCoverer::cover_cap(
  self : RegionCoverer,
  cap : Cap,
) -> Result[ConstrainedCovering, S2Error] {
  self.cover(cell => cap.may_intersect_cell(cell), cell => {
    cap.contains_cell(cell)
  })
}

///|
pub fn RegionCoverer::cover_rect(
  self : RegionCoverer,
  rect : LatLngRect,
) -> Result[ConstrainedCovering, S2Error] {
  self.cover(cell => rect.may_intersect_cell(cell), cell => {
    rect.contains_cell(cell)
  })
}
