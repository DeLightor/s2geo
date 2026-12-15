// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn main {
  let init_start = @bench.monotonic_clock_start()
  let inputs : Array[(Double, Double)] = []
  let outputs : Array[UInt64] = Array::make(100000, 0UL)
  for i in 0..<100000 {
    inputs.push(((i % 170).to_double() - 85.0, (i % 350).to_double() - 175.0))
  }
  let init_us = @bench.monotonic_clock_end(init_start)
  let loop_start = @bench.monotonic_clock_start()
  for i in 0..<inputs.length() {
    let (lat, lng) = inputs[i]
    let p = @s2geo.LatLng::from_degrees(lat, lng).unwrap()
    outputs[i] = @s2geo.CellId::from_lat_lng(p).raw()
  }
  let loop_us = @bench.monotonic_clock_end(loop_start)
  println("timing \{init_us} \{loop_us}")
  for id in outputs {
    println(id)
  }
}
