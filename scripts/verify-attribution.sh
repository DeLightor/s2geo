#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
# Read-only verification of locked source digests and attribution headers.
set -euo pipefail
if [[ -n "${MOONBIT_COMP_ROOT:-}" && -f "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh" ]]; then
  source "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh"
fi
cd "$(dirname "$0")/.."
export GOMODCACHE="${GOMODCACHE:-$(go env GOMODCACHE)}"
export GOROOT="${GOROOT:-$(go env GOROOT)}"
python3 -B - <<'PY'
import hashlib
import os
from pathlib import Path
import sys
sys.path.insert(0, str(Path.cwd() / 'scripts'))
from toml_compat import loads as _loads

root = Path.cwd()
lock = _loads((root / 'tools/upstream.lock').read_text())
geo = Path(os.environ['GOMODCACHE']) / 'github.com/golang' / ('geo@' + lock['go_pseudo_version'])
entries = lock['file_map']
if len(entries) != 23:
    sys.exit(f'expected 23 mappings, got {len(entries)}')
errors = []
# A local port can map to multiple upstream files but has one current digest.
local_digests = {}
for entry in entries:
    name = entry['upstream']
    previous = local_digests.setdefault(entry['local'], entry['local_sha256'])
    if previous != entry['local_sha256']:
        errors.append(f"inconsistent local digest for {entry['local']}")
    upstream = (Path(os.environ['GOROOT']) / 'src' / name.split(':', 1)[1]
                if name.startswith('go1.27.5:') else geo / name)
    local = root / entry['local']
    for kind, path, expected in [('upstream', upstream, entry['upstream_sha256']),
                                 ('local', local, entry['local_sha256'])]:
        try:
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
        except OSError as exc:
            errors.append(f'{kind} {path}: {exc}')
            continue
        if actual != expected:
            errors.append(f'{kind} {path}: expected {expected}, got {actual}')
    if upstream.exists():
        header = '\n'.join(upstream.read_text().splitlines()[:8])
        if name.startswith('go1.27.5:'):
            if 'The Go Authors' not in header or 'BSD-style' not in header:
                errors.append(f'{upstream}: missing Go copyright/license header')
        elif 'Copyright' not in header or 'Apache License' not in header:
            errors.append(f'{upstream}: missing upstream copyright/license header')
    if local.exists():
        header = '\n'.join(local.read_text().splitlines()[:6])
        if 'Copyright' not in header or ('Apache License' not in header and 'BSD-3-Clause' not in header):
            errors.append(f'{local}: missing copyright/license header')
        if name.startswith('go1.27.5:') and ('The Go Authors' not in header or 'LICENSE-GO' not in header):
            errors.append(f'{local}: missing Go attribution')
        if not name.startswith('go1.27.5:') and entry['local'] != 'coverer.mbt' and 'Google Inc.' not in header:
            errors.append(f'{local}: missing Google attribution')
source_paths = (list(root.glob('*.mbt')) + list((root / 'benchmarks/m8').rglob('*.mbt'))
                + list((root / 'examples/map-demo').rglob('*.mbt')))
for path in sorted(source_paths):
    if path.name in ('s2_diff_generated_test.mbt', 's2_gate_selfcheck_test.mbt'):
        continue
    header = '\n'.join(path.read_text().splitlines()[:6])
    if 'Copyright' not in header or ('Apache License' not in header and 'BSD-3-Clause' not in header):
        errors.append(f'{path}: missing copyright/license header')
if errors:
    print('\n'.join(errors), file=sys.stderr)
    sys.exit(1)
print(f'PASS: {len(entries)} upstream/local SHA-256 mappings and source headers')
PY
