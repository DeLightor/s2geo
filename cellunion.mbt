// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/s2/cellunion.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with a distinct normalized union type.

///|
#derive(Eq, Debug)
pub struct NormalizedCellUnion {
  priv ids : Array[CellId]
}

///|
pub fn NormalizedCellUnion::from_cell_ids(
  ids : Array[CellId],
) -> NormalizedCellUnion {
  let sorted : Array[CellId] = []
  for id in ids {
    sorted.push(id)
  }
  sorted.sort_by((left, right) => left.bits.compare(right.bits))
  let output : Array[CellId] = []
  for id in sorted {
    let mut candidate = id
    if output.length() > 0 && output[output.length() - 1].contains(candidate) {
      continue
    }
    while output.length() > 0 && candidate.contains(output[output.length() - 1]) {
      ignore(output.pop())
    }
    while output.length() >= 3 && !candidate.is_face() {
      let count = output.length()
      let parent = match candidate.parent(candidate.level() - 1) {
        Ok(value) => value
        Err(_) => abort("non-face must have a parent")
      }
      if output[count - 3].level() != candidate.level() ||
        output[count - 2].level() != candidate.level() ||
        output[count - 1].level() != candidate.level() ||
        !parent.contains(output[count - 3]) ||
        !parent.contains(output[count - 2]) ||
        !parent.contains(output[count - 1]) {
        break
      }
      ignore(output.pop())
      ignore(output.pop())
      ignore(output.pop())
      candidate = parent
    }
    output.push(candidate)
  }
  { ids: output, }
}

///|
pub fn NormalizedCellUnion::cell_ids(
  self : NormalizedCellUnion,
) -> Array[CellId] {
  let result : Array[CellId] = []
  for id in self.ids {
    result.push(id)
  }
  result
}

///|
pub fn NormalizedCellUnion::len(self : NormalizedCellUnion) -> Int32 {
  self.ids.length()
}

///|
pub fn NormalizedCellUnion::is_empty(self : NormalizedCellUnion) -> Bool {
  self.ids.is_empty()
}

///|
pub fn NormalizedCellUnion::contains_cell_id(
  self : NormalizedCellUnion,
  id : CellId,
) -> Bool {
  for cell in self.ids {
    if cell.contains(id) {
      return true
    }
  }
  false
}

///|
pub fn NormalizedCellUnion::contains_point(
  self : NormalizedCellUnion,
  point : Point3,
) -> Bool {
  self.contains_cell_id(CellId::from_point(point))
}

///|
pub fn NormalizedCellUnion::intersects_cell_id(
  self : NormalizedCellUnion,
  id : CellId,
) -> Bool {
  for cell in self.ids {
    if cell.intersects(id) {
      return true
    }
  }
  false
}

///|
pub fn NormalizedCellUnion::contains_union(
  self : NormalizedCellUnion,
  other : NormalizedCellUnion,
) -> Bool {
  for id in other.ids {
    if !self.contains_cell_id(id) {
      return false
    }
  }
  true
}

///|
pub fn NormalizedCellUnion::intersects_union(
  self : NormalizedCellUnion,
  other : NormalizedCellUnion,
) -> Bool {
  for id in other.ids {
    if self.intersects_cell_id(id) {
      return true
    }
  }
  false
}

///|
pub fn NormalizedCellUnion::union(
  self : NormalizedCellUnion,
  other : NormalizedCellUnion,
) -> NormalizedCellUnion {
  let combined = self.cell_ids()
  for id in other.ids {
    combined.push(id)
  }
  NormalizedCellUnion::from_cell_ids(combined)
}

///|
pub fn NormalizedCellUnion::intersection(
  self : NormalizedCellUnion,
  other : NormalizedCellUnion,
) -> NormalizedCellUnion {
  let result : Array[CellId] = []
  let mut left = 0
  let mut right = 0
  while left < self.ids.length() && right < other.ids.length() {
    let first = self.ids[left]
    let second = other.ids[right]
    if first.contains(second) {
      result.push(second)
      right = right + 1
      if first == second {
        left = left + 1
      }
    } else if second.contains(first) {
      result.push(first)
      left = left + 1
    } else if first.bits < second.bits {
      left = left + 1
    } else {
      right = right + 1
    }
  }
  NormalizedCellUnion::from_cell_ids(result)
}

///|
fn subtract_cell(
  id : CellId,
  other : NormalizedCellUnion,
  output : Array[CellId],
) -> Unit {
  if other.contains_cell_id(id) {
    return
  }
  if !other.intersects_cell_id(id) {
    output.push(id)
    return
  }
  match id.children() {
    Ok(children) =>
      for child in children {
        subtract_cell(child, other, output)
      }
    Err(_) => abort("a partially overlapping cell must have children")
  }
}

///|
pub fn NormalizedCellUnion::difference(
  self : NormalizedCellUnion,
  other : NormalizedCellUnion,
) -> NormalizedCellUnion {
  let result : Array[CellId] = []
  for id in self.ids {
    subtract_cell(id, other, result)
  }
  NormalizedCellUnion::from_cell_ids(result)
}

///|
/// Expands into a non-normalized list, limited to one million output cells.
pub fn NormalizedCellUnion::denormalize(
  self : NormalizedCellUnion,
  min_level : Int32,
  level_mod : Int32,
) -> Result[Array[CellId], S2Error] {
  if min_level < 0 || min_level > 30 || level_mod < 1 || level_mod > 3 {
    return Err(InvalidLevel)
  }
  let output : Array[CellId] = []
  for id in self.ids {
    let level = id.level()
    let mut target = if level < min_level { min_level } else { level }
    if level_mod > 1 {
      target = target + (30 - (target - min_level)) % level_mod
      if target > 30 {
        target = 30
      }
    }
    let remaining = 1000000 - output.length()
    match id.descendants(target, remaining) {
      Err(error) => return Err(error)
      Ok(descendants) =>
        for descendant in descendants {
          output.push(descendant)
        }
    }
  }
  Ok(output)
}
