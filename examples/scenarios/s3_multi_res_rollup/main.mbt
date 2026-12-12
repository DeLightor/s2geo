// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn add(m : Map[UInt64, Int32], id : UInt64, weight : Int32) -> Unit {
  let previous = match m.get(id) {
    Some(v) => v
    None => 0
  }
  m[id] = previous + weight
}

///|
fn rollup(input : Map[UInt64, Int32], level : Int32) -> Map[UInt64, Int32] {
  let output : Map[UInt64, Int32] = Map([])
  for raw, weight in input {
    let parent = @s2geo.CellId::from_raw(raw).unwrap().parent(level).unwrap()
    add(output, parent.raw(), weight)
  }
  output
}

///|
fn total(input : Map[UInt64, Int32]) -> Int32 {
  let mut sum = 0
  for _, weight in input {
    sum = sum + weight
  }
  sum
}

///|
fn run_s3() -> (Bool, Bool, Int32, Array[Int32], @s2geo.CellId) {
  let points = @common.synthetic(4900, 20261212U)
  for i in 0..<100 {
    points.push(
      @common.point(
        4900 + i,
        ((i % 11).to_double() - 5.0) * 0.02,
        45.0 + ((i % 10).to_double() - 5.0) * 0.02,
      ),
    )
  }
  let l16 : Map[UInt64, Int32] = Map([])
  for p in points {
    add(l16, p.id.parent(16).unwrap().raw(), 1 + p.index % 5)
  }
  let l12 = rollup(l16, 12)
  let l8 = rollup(l12, 8)
  let l4 = rollup(l8, 4)
  let weight = total(l16)
  let conserved = weight == total(l12) &&
    weight == total(l8) &&
    weight == total(l4)
  let f0 = @s2geo.CellId::from_face(0).unwrap()
  let f1 = @s2geo.CellId::from_face(1).unwrap()
  let f2 = @s2geo.CellId::from_face(2).unwrap()
  let children = f2.children().unwrap()
  let raw = [
    f0,
    f0.child(0).unwrap(),
    f1,
    children[0],
    children[1],
    children[2],
    children[3],
    children[0],
  ]
  let service = @s2geo.NormalizedCellUnion::normalize(raw)
  let exclusions = [f0.child(0).unwrap(), f1.child(2).unwrap(), children[1]]
  let exclusion = @s2geo.NormalizedCellUnion::normalize(exclusions)
  let diff = service.difference(exclusion)
  let inter = service.intersection(exclusion)
  let mut identities = service.len() == 3
  for p in points {
    let in_service = f0.contains(p.id) || f1.contains(p.id) || f2.contains(p.id)
    let in_exclusion = exclusions[0].contains(p.id) ||
      exclusions[1].contains(p.id) ||
      exclusions[2].contains(p.id)
    if diff.contains_cell_id(p.id) != (in_service && !in_exclusion) ||
      inter.contains_cell_id(p.id) != (in_service && in_exclusion) {
      identities = false
    }
  }
  (
    conserved,
    identities,
    weight,
    [l16.length(), l12.length(), l8.length(), l4.length()],
    f0,
  )
}

///|
fn main {
  let (conserved, identities, weight, counts, example) = run_s3()
  let ok = conserved && identities
  let hex = @common.hex(example)
  let token = example.to_token()
  if @env.args().contains("--json") {
    println(
      "{\"weight_conserved\":\{conserved},\"set_identities_ok\":\{identities},\"total_weight\":\{weight},\"cell_id_hex\":\"\{hex}\",\"token\":\"\{token}\"}",
    )
  } else {
    println("S3: multiresolution rollup")
    println("Inputs: 5000 fixed events, including face-edge hotspot")
    println("Total weight: \{weight}")
    println("L16 cells: \{counts[0]}")
    println("L12 cells: \{counts[1]}")
    println("L8 cells: \{counts[2]}; L4 cells: \{counts[3]}")
    println("Weight conserved: \{conserved}")
    println("Set identities: \{identities}; example \{hex} (token \{token})")
    if ok {
      println("[PASS]")
    } else {
      println("[FAIL]")
      @env.exit(1)
    }
  }
  if !ok {
    @env.exit(1)
  }
}
