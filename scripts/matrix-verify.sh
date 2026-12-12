#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail
if [[ -n "${MOONBIT_COMP_ROOT:-}" && -f "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh" ]]; then
  source "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh"
fi
cd "$(dirname "$0")/.."
packages=(examples/minimal examples/scenarios/s1_viewport_dateline examples/scenarios/s2_cap_radius_search examples/scenarios/s3_multi_res_rollup)
for package in "${packages[@]}"; do
  output=$(moon run --quiet "$package" --target native)
  lines=$(printf '%s\n' "$output" | wc -l | tr -d ' ')
  last=$(printf '%s\n' "$output" | tail -n 1)
  if (( lines < 8 || lines > 12 )) || [[ "$last" != '[PASS]' ]]; then
    printf 'Invalid default output for %s (%s lines):\n%s\n' "$package" "$lines" "$output" >&2
    exit 1
  fi
  json=$(moon run --quiet "$package" --target native -- --json)
  python3 -B scripts/validate_scenario_json.py "$package" "$json"
done
