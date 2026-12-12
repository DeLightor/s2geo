#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail
source "${MOONBIT_COMP_ROOT:?source ops/toolchain-env.sh first}/ops/toolchain-env.sh"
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
  python3 - "$package" "$json" <<'PY'
import json, re, sys

def pairs(items):
    result = {}
    for key, value in items:
        if key in result:
            raise ValueError(f'duplicate key: {key}')
        result[key] = value
    return result

name, data = sys.argv[1:]
obj = json.loads(data, object_pairs_hook=pairs, parse_constant=lambda x: (_ for _ in ()).throw(ValueError(x)))
if not isinstance(obj, dict):
    raise ValueError('expected object')
hex_id, token = obj.get('cell_id_hex'), obj.get('token')
if not isinstance(hex_id, str) or not re.fullmatch(r'[0-9a-f]{16}', hex_id):
    raise ValueError('invalid CellId hex')
if token != (hex_id.rstrip('0') or '0'):
    raise ValueError('token does not match CellId')
if name.endswith('/minimal'):
    assert obj.get('covered') is True
elif name.endswith('/s1_viewport_dateline'):
    assert type(obj.get('false_negatives')) is int and obj['false_negatives'] == 0
    assert obj.get('valid_cover') is True
    assert type(obj.get('extreme_cells')) is int and obj['extreme_cells'] > 8
elif name.endswith('/s2_cap_radius_search'):
    assert obj.get('missed_ids') == []
    assert obj.get('top_k_matches') is True and obj.get('invalid_rejected') is True
elif name.endswith('/s3_multi_res_rollup'):
    assert obj.get('weight_conserved') is True and obj.get('set_identities_ok') is True
else:
    raise ValueError('unknown package')
print(f'{name}: default and JSON PASS')
PY
done
