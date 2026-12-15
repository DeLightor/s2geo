#!/usr/bin/env bash
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
set -euo pipefail
if [[ -n "${MOONBIT_COMP_ROOT:-}" && -f "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh" ]]; then
  source "$MOONBIT_COMP_ROOT/ops/toolchain-env.sh"
fi
cd "$(dirname "$0")/.."
moon build --target native --release
moon build --target js --release
moon build --target wasm-gc --release
bench_dir=$(mktemp -d "${TMPDIR:-/tmp}/s2geo-bench.XXXXXXXX")
trap 'rm -rf "$bench_dir"' EXIT
export S2GEO_BENCH_DIR="$bench_dir"
(cd tools/s2-oracle-go && go build -o "$bench_dir/go-bench" ./cmd/bench)
python3 -B - <<'PY'
import gzip
import os
from pathlib import Path
import platform
import statistics
import subprocess
import time

root = Path.cwd()
exe = root/'_build/native/release/build/benchmarks/micro/micro.exe'
goexe = Path(os.environ['S2GEO_BENCH_DIR'])/'go-bench'
commit = (subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip()
          if (root / '.git').exists() else 'unknown')
print('Core commit:', commit)
print(subprocess.check_output(['moon','version','--all'],text=True).strip())
print(subprocess.check_output(['go','version'],text=True).strip())
print('OS:',platform.platform(), platform.machine())
if platform.system() == 'Darwin':
    for key in ('machdep.cpu.brand_string','hw.memsize'):
        print(key+':',subprocess.check_output(['sysctl','-n',key],text=True).strip())
print('\nMicrobenchmark (5 process samples, median wall time, setup and process startup included)')
print('operation | iterations | Moon ms | Moon ops/s | Go ms | Go ops/s | checksums')
for kind,n in [('latlng',100000),('token_parent_neighbors',100000),('normalize',10000),('set_ops',10000),('cover_cap',1000),('cover_rect',1000)]:
    medians=[]; checks=[]
    for binary in (exe,goexe):
        subprocess.check_output([str(binary),kind],text=True)
        durations=[]; outputs=[]
        for _ in range(5):
            start=time.perf_counter_ns()
            out=subprocess.check_output([str(binary),kind],text=True).strip()
            durations.append((time.perf_counter_ns()-start)/1e9)
            outputs.append(out)
        if len(set(outputs)) != 1 or outputs[0].split()[:2] != [kind,str(n)]:
            raise RuntimeError('inconsistent benchmark output: '+repr(outputs))
        medians.append(statistics.median(durations)); checks.append(outputs[0].split()[2])
    print(f'{kind} | {n} | {medians[0]*1000:.3f} | {n/medians[0]:.0f} | {medians[1]*1000:.3f} | {n/medians[1]:.0f} | {checks[0]} / {checks[1]}')
print('\nEnd-to-end (5 process samples, median wall time; includes startup)')
for name in ('s1_viewport_dateline','s2_cap_radius_search','s3_multi_res_rollup'):
    path=root/'_build/native/release/build/examples/scenarios'/name/(name+'.exe')
    subprocess.check_output([str(path)])
    samples=[]
    for _ in range(5):
        start=time.perf_counter_ns(); out=subprocess.check_output([str(path)],text=True)
        if not out.rstrip().endswith('[PASS]'): raise RuntimeError(name+' failed')
        samples.append((time.perf_counter_ns()-start)/1e6)
    print(name, 'median_ms', f'{statistics.median(samples):.3f}', 'samples_ms', ','.join(f'{x:.3f}' for x in samples))
print('\nSize: minimal example executable, includes runtime and linked code; gzip -9 via gzip command')
for target,ext in [('js','js'),('wasm-gc','wasm')]:
    path=root/f'_build/{target}/release/build/examples/minimal/minimal.{ext}'
    raw=path.read_bytes()
    compressed=subprocess.check_output(['gzip','-9','-c'],input=raw)
    print(target,'raw_bytes',len(raw),'gzip9_bytes',len(compressed))
PY
