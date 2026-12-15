// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn main {
  let end_to_end_start = @bench.monotonic_clock_start()
  let args = @env.args()
  if args.length() != 4 + 20 + 4868 * 2 {
    abort("expected mode, repetitions, max cells, ten centers, and 4868 points")
  }
  let mode = args[1]
  if mode != "brute" && mode != "s2" {
    abort("invalid mode")
  }
  let repeats = try! @string.parse_int(args[2][:])
  if repeats < 1 {
    abort("invalid repetitions")
  }
  let max_cells = try! @string.parse_int(args[3][:])
  if max_cells < 1 {
    abort("invalid max cells")
  }
  let centers = []
  for i in 0..<10 {
    centers.push(Point::{
      lat: try! @string.parse_double(args[4 + i * 2][:]),
      lon: try! @string.parse_double(args[5 + i * 2][:]),
      index: i,
    })
  }
  let points = []
  for i in 0..<4868 {
    points.push(Point::{
      lat: try! @string.parse_double(args[24 + i * 2][:]),
      lon: try! @string.parse_double(args[25 + i * 2][:]),
      index: i,
    })
  }
  let parse_us = @bench.monotonic_clock_end(end_to_end_start)
  let build_start = @bench.monotonic_clock_start()
  let index = if mode == "s2" { build_index(points) } else { [] }
  let build_us = @bench.monotonic_clock_end(build_start)
  let radii = [500.0, 2000.0, 5000.0]
  let durations : Array[(Int32, Double)] = []
  let mut checksum = 0
  for round in 0..<(repeats + 3) {
    for c in 0..<10 {
      for r in 0..<3 {
        let start = @bench.monotonic_clock_start()
        let selected = if mode == "s2" {
          candidates(index, centers[c], radii[r], max_cells)
        } else {
          points
        }
        let hits = nearby(selected, centers[c], radii[r])
        let elapsed = @bench.monotonic_clock_end(start)
        checksum = checksum + hits.length()
        if round >= 3 {
          durations.push((c * 3 + r, elapsed))
        }
      }
    }
  }
  let end_to_end_us = @bench.monotonic_clock_end(end_to_end_start)
  println("B \{build_us} \{checksum} \{parse_us} \{end_to_end_us}")
  for (q, elapsed) in durations {
    println("T \{q} \{elapsed}")
  }
  for c in 0..<10 {
    for r in 0..<3 {
      let q = c * 3 + r
      let selected = if mode == "s2" {
        candidates(index, centers[c], radii[r], max_cells)
      } else {
        points
      }
      for p in selected {
        if mode == "s2" {
          println("C \{q} \{p.index}")
        }
        let d = distance(centers[c], p)
        println("D \{q} \{p.index} \{d}")
        if d <= radii[r] {
          println("M \{q} \{p.index} \{d}")
        }
      }
    }
  }
}
