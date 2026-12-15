#!/usr/bin/env python3
"""Compare three prebuilt release binaries, retaining every output and sample."""
import argparse
import hashlib
from pathlib import Path
import platform
import statistics
import subprocess
import time

parser = argparse.ArgumentParser()
for name in ("before", "after", "go", "before-micro", "after-micro", "go-micro"):
    parser.add_argument("--" + name, type=Path, required=True)
parser.add_argument("--output-dir", type=Path, required=True)
args = parser.parse_args()
args.output_dir.mkdir(parents=True, exist_ok=True)
split = {name: getattr(args, name) for name in ("before", "after", "go")}
micro = {name: getattr(args, name + "_micro") for name in split}
samples = {name: [] for name in split}
whole = {name: [] for name in split}
print("platform", platform.platform(), platform.machine(), flush=True)
print("split: initialization and checked LatLng-to-CellId loop, microseconds; serialization excluded", flush=True)
print("whole: existing latlng microbenchmark process, milliseconds; startup and setup included", flush=True)
for name in split:
    subprocess.check_output([str(split[name])])
    subprocess.check_output([str(micro[name]), "latlng"])
reference = None
order = ("before", "go", "after")
for round_number in range(5):
    for name in order[round_number % 3 :] + order[: round_number % 3]:
        output = subprocess.check_output([str(split[name])])
        header, values = output.split(b"\n", 1)
        fields = header.split()
        if len(fields) != 3 or fields[0] != b"timing" or len(values.splitlines()) != 100000:
            raise RuntimeError(f"invalid output from {name}")
        if reference is None:
            reference = values
        if values != reference:
            raise RuntimeError(f"per-element mismatch in round {round_number + 1}: {name}")
        (args.output_dir / f"round-{round_number + 1}-{name}.txt").write_bytes(output)
        init, loop = map(float, fields[1:])
        samples[name].append((init, loop))
        print("split", round_number + 1, name, init, loop, hashlib.sha256(values).hexdigest(), flush=True)
        start = time.perf_counter_ns()
        output = subprocess.check_output([str(micro[name]), "latlng"], text=True).strip()
        elapsed = (time.perf_counter_ns() - start) / 1e6
        if output != "latlng 100000 169966984701125990":
            raise RuntimeError(f"unexpected whole-process output: {name} {output}")
        whole[name].append(elapsed)
        print("whole", round_number + 1, name, elapsed, output, flush=True)
for name in split:
    for label, values in (("init_us", [v[0] for v in samples[name]]),
                          ("loop_us", [v[1] for v in samples[name]]),
                          ("whole_ms", whole[name])):
        print("summary", name, label, "median", statistics.median(values),
              "min", min(values), "max", max(values), flush=True)
