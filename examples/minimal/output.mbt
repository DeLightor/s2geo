// Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.

///|
fn show_result(
  id : @s2geo.CellId,
  rect : @s2geo.LatLngRect,
  cover : @s2geo.ConstrainedCovering,
) -> Unit {
  let token = id.to_token()
  let raw = id.raw().to_string(radix=16)
  let hex = "0".repeat(16 - raw.length()) + raw
  let ok = rect.contains_latlng(id.to_lat_lng()) &&
    cover.normalized().contains_cell_id(id)
  if @env.args().contains("--json") {
    println(
      "{\"cell_id_hex\":\"\{hex}\",\"token\":\"\{token}\",\"covered\":\{ok}}",
    )
  } else {
    println(
      "Minimal S2 example\nInput: 31.23, 121.47\nCell: \{hex}\nToken: \{token}\nRectangle: 2 x 2 degrees\nRectangle valid: \{rect.is_valid()}\nCover cells: \{cover.cell_ids().length()}\nPoint covered: \{ok}",
    )
    if ok {
      println("[PASS]")
    } else {
      println("[FAIL]")
    }
  }
  if !ok {
    @env.exit(1)
  }
}
