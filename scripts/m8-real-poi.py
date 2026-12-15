#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Run the native M8 comparison against externally held, hash-locked OSM data."""
import argparse
import datetime
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import statistics
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
REPO = Path(__file__).resolve().parents[1]
DATA_SHA = "ed97300e15168079c561706b0473a373a9254a3bb111f3cf152d094a7a04d1b8"
QUERY_SHA = "c9c4cdd29c93c722230e3aa954cd5f5cdc7b1717a7ccf31730e7622425e5c4a7"
TRUTH_SHA = "3246744776a88f4c103b3a6933b7aaf79266cebc163fdc17e83f3751db10a227"
EARTH = 6371010.0


def checked(path, digest):
    data = path.read_bytes()
    actual = hashlib.sha256(data).hexdigest()
    if actual != digest:
        raise ValueError("SHA-256 mismatch for %s: %s" % (path, actual))
    return data


def vector(lat, lon):
    lat, lon = math.radians(lat), math.radians(lon)
    return (math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat))


def distance(a, b):
    x = a[1] * b[2] - a[2] * b[1]
    y = a[2] * b[0] - a[0] * b[2]
    z = a[0] * b[1] - a[1] * b[0]
    return EARTH * math.atan2(math.sqrt(x*x + y*y + z*z), a[0]*b[0] + a[1]*b[1] + a[2]*b[2])


def ids_sha(ids):
    return hashlib.sha256(("".join(x + "\n" for x in sorted(ids))).encode("utf-8")).hexdigest()


def quantile(values, q):
    return sorted(values)[math.ceil(q * len(values)) - 1]


def summary(values):
    return {"median": statistics.median(values), "min": min(values), "max": max(values)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", type=Path, default=ROOT / ".tmp/m8-poi-raw/xiamen_poi.jsonl")
    parser.add_argument("--query-set", type=Path, default=ROOT / "ops/m8-real-poi-evidence/query_set.json")
    parser.add_argument("--truth", type=Path, default=ROOT / "ops/m8-real-poi-evidence/query_reference_truth.json")
    default_run = datetime.datetime.now(datetime.timezone.utc).strftime("run-%Y%m%dT%H%M%SZ")
    parser.add_argument("--output", type=Path, default=ROOT / "ops/m8-real-poi-evidence/bench-results" / default_run)
    parser.add_argument("--moon", type=Path, default=REPO / "_build/native/release/build/benchmarks/m8/m8.exe")
    parser.add_argument("--go", type=Path, default=ROOT / ".tmp/m8/go-m8")
    parser.add_argument("--cover-cells", type=int, default=8)
    parser.add_argument("--compare-cells", type=int, default=16)
    parser.add_argument("--rounds", type=int, default=5)
    parser.add_argument("--repeats", type=int, default=10)
    parser.add_argument("--rss", action="store_true", help="run separate macOS peak-RSS measurements")
    args = parser.parse_args()
    if args.rounds < 5 or args.repeats < 1 or args.cover_cells < 1 or args.compare_cells < 1:
        parser.error("at least five rounds and one repetition are required")
    if not args.output.resolve().is_relative_to(ROOT.resolve()):
        parser.error("output must be inside the project root")
    if args.output.resolve().is_relative_to(REPO.resolve()):
        parser.error("output must be outside the code repository")
    if args.output.exists() and any(args.output.iterdir()):
        parser.error("output directory must be empty to preserve existing evidence")
    t0 = time.perf_counter_ns()
    raw = checked(args.dataset, DATA_SHA)
    records = [json.loads(line) for line in raw.splitlines() if line.strip()]
    if len(records) != 4868 or len({p["id"] for p in records}) != 4868:
        raise ValueError("dataset must contain 4868 unique POI IDs")
    query = json.loads(checked(args.query_set, QUERY_SHA))
    reference = json.loads(checked(args.truth, TRUTH_SHA))
    load_ms = (time.perf_counter_ns() - t0) / 1e6
    centers = query["centers"]
    if len(centers) != 10 or query["radii_m"] != [500, 2000, 5000] or len(reference["queries"]) != 30:
        raise ValueError("unexpected query set or reference")
    vecs = [vector(p["lat"], p["lon"]) for p in records]
    expected = []
    expected_dist = []
    for c in centers:
        cv = vector(c["lat"], c["lon"])
        distances = [distance(cv, v) for v in vecs]
        for radius in query["radii_m"]:
            matches = {i for i, d in enumerate(distances) if d <= radius}
            ref = reference["queries"][len(expected)]
            qid = "%s__r%d" % (c["id"], radius)
            actual_min = min((distances[i] for i in matches), default=0.0)
            actual_max = max((distances[i] for i in matches), default=0.0)
            if (ref["query_id"] != qid or ref["count"] != len(matches)
                    or ref["ids_sha256"] != ids_sha(records[i]["id"] for i in matches)
                    or abs(ref["min_distance_m"] - actual_min) > 1e-6
                    or abs(ref["max_distance_m"] - actual_max) > 1e-6):
                raise ValueError("independent brute-force truth disagrees at " + ref["query_id"])
            expected.append(matches)
            expected_dist.append(distances)
    args.output.mkdir(parents=True, exist_ok=True)
    executables = {
        "brute": (args.go, "brute", args.cover_cells),
        "go": (args.go, "s2", args.cover_cells),
        "moon": (args.moon, "s2", args.cover_cells),
        "go_before": (args.go, "s2", args.compare_cells),
        "moon_before": (args.moon, "s2", args.compare_cells),
    }
    results = {name: [] for name in executables}
    print("© OpenStreetMap contributors (ODbL 1.0)")
    if (REPO / ".git").exists():
        commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=REPO, text=True).strip()
        dirty = bool(subprocess.check_output(["git", "status", "--porcelain"], cwd=REPO, text=True))
    else:
        commit, dirty = "unknown", None
    print("commit", commit, "working_tree_dirty", dirty)
    print("toolchain_lock_sha256", hashlib.sha256((REPO / "toolchain.lock").read_bytes()).hexdigest())
    print("go_s2_commit 060cd74ed0c3091d6976a8b79cdc9b7313294aa4")
    print("dataset", DATA_SHA, "query_set", QUERY_SHA, "truth", TRUTH_SHA)
    print("host", platform.platform(), platform.machine(), "python", sys.version.split()[0])
    print("load_ms", load_ms, "records", len(records), "queries", len(expected), flush=True)
    for run in range(args.rounds):
        names = list(executables)
        for name in names[run % len(names):] + names[:run % len(names)]:
            exe, mode, max_cells = executables[name]
            load_start = time.perf_counter_ns()
            current = [json.loads(line) for line in checked(args.dataset, DATA_SHA).splitlines() if line.strip()]
            if len(current) != 4868:
                raise ValueError("dataset record count changed")
            argv = []
            for p in list(centers) + current:
                argv.extend((str(p["lat"]), str(p["lon"])))
            run_load_ms = (time.perf_counter_ns() - load_start) / 1e6
            start = time.perf_counter_ns()
            result = subprocess.run([str(exe), mode, str(args.repeats), str(max_cells)] + argv, capture_output=True, check=True)
            wall_ms = (time.perf_counter_ns() - start) / 1e6
            (args.output / ("%s-%d.txt" % (name, run + 1))).write_bytes(result.stdout)
            timings, matched, candidates = [], [set() for _ in range(30)], [set() for _ in range(30)]
            evaluated = [set() for _ in range(30)]
            max_error = 0.0
            build_us = None
            parse_us = None
            end_to_end_us = None
            checksum = None
            for line in result.stdout.decode().splitlines():
                fields = line.split()
                if fields[0] == "B":
                    build_us = float(fields[1])
                    checksum = int(fields[2])
                    if len(fields) == 5:
                        parse_us = float(fields[3])
                        end_to_end_us = float(fields[4])
                elif fields[0] == "T":
                    timings.append((int(fields[1]), float(fields[2])))
                elif fields[0] == "C":
                    q, i = map(int, fields[1:])
                    if i in candidates[q]:
                        raise ValueError("duplicate candidate")
                    candidates[q].add(i)
                elif fields[0] == "D":
                    q, i = map(int, fields[1:3])
                    if i in evaluated[q]:
                        raise ValueError("duplicate distance")
                    evaluated[q].add(i)
                    observed = float(fields[3])
                    if not math.isfinite(observed):
                        raise ValueError("non-finite distance")
                    max_error = max(max_error, abs(observed - expected_dist[q][i]))
                elif fields[0] == "M":
                    q, i = map(int, fields[1:3])
                    if i in matched[q]:
                        raise ValueError("duplicate result")
                    matched[q].add(i)
                    observed = float(fields[3])
                    if not math.isfinite(observed):
                        raise ValueError("non-finite distance")
                    max_error = max(max_error, abs(observed - expected_dist[q][i]))
                else:
                    raise ValueError("unrecognized output: " + line)
            if build_us is None or checksum != (args.repeats + 3) * sum(map(len, expected)) or len(timings) != 30 * args.repeats or max_error > 1e-6:
                raise ValueError("invalid timings or distance accuracy for " + name)
            if name == "brute":
                candidates = [set(range(4868)) for _ in range(30)]
            diagnostics = []
            for q in range(30):
                if evaluated[q] != candidates[q]:
                    raise ValueError("distance evaluations do not match candidates")
                missing_c = expected[q] - candidates[q]
                missing_r = expected[q] - matched[q]
                extra = matched[q] - expected[q]
                if missing_c or missing_r or extra:
                    raise ValueError("%s query %d missing candidates=%s missing result=%s extra=%s" % (name, q, missing_c, missing_r, extra))
                false_positive = len(candidates[q] - expected[q])
                diagnostics.append({"query_id": reference["queries"][q]["query_id"], "candidates": len(candidates[q]), "false_positives": false_positive, "fp_rate": false_positive / len(candidates[q]) if candidates[q] else 0.0, "candidate_missed": 0, "result_missed": 0, "ids_sha256": ids_sha(records[i]["id"] for i in matched[q])})
            aggregate = {}
            for label, k in (("all", None), ("500m", 0), ("2000m", 1), ("5000m", 2)):
                values = [us for q, us in timings if k is None or q % 3 == k]
                aggregate[label] = {"qps": len(values) * 1e6 / sum(values), "p50_us": quantile(values, .50), "p95_us": quantile(values, .95), "p99_us": quantile(values, .99), "max_us": max(values)}
            total_candidates = sum(x["candidates"] for x in diagnostics)
            record = {"run": run + 1, "max_cells": max_cells, "build_us": build_us, "input_parse_us": parse_us, "end_to_end_us_excluding_file_io": end_to_end_us, "wall_ms_including_diagnostics": wall_ms, "file_load_ms": run_load_ms, "queries": aggregate, "max_distance_error_m": max_error, "mean_candidates": total_candidates / 30, "micro_fp_rate": sum(x["false_positives"] for x in diagnostics) / total_candidates if total_candidates else 0.0, "diagnostics": diagnostics, "latencies_us": timings}
            results[name].append(record)
            print("run", run + 1, name, "build_us", build_us, "qps", aggregate["all"]["qps"], "max_error_m", max_error, "mean_candidates", record["mean_candidates"], "micro_fp_rate", record["micro_fp_rate"], flush=True)
    rss = {}
    if args.rss:
        if sys.platform != "darwin":
            raise ValueError("--rss currently requires macOS /usr/bin/time -l")
        for name in ("brute", "go", "moon"):
            exe, mode, max_cells = executables[name]
            measurement = subprocess.run(["/usr/bin/time", "-l", str(exe), mode, "1", str(max_cells)] + argv,
                                         stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True)
            report = measurement.stderr.decode()
            (args.output / (name + "-rss.log")).write_text(report)
            match = re.search(r"(\d+)\s+maximum resident set size", report)
            if not match:
                raise ValueError("missing maximum resident set size: " + name)
            rss[name] = int(match.group(1))
            print("rss", name, rss[name], "bytes", rss[name] / (1024 * 1024), "MiB", flush=True)
    for name, runs in results.items():
        print("summary", name, "build_us", summary([x["build_us"] for x in runs]), "qps", summary([x["queries"]["all"]["qps"] for x in runs]), flush=True)
    (args.output / "results.json").write_text(json.dumps({"commit": commit, "working_tree_dirty": dirty, "dataset_sha256": DATA_SHA, "query_sha256": QUERY_SHA, "truth_sha256": TRUTH_SHA, "load_ms": load_ms, "peak_rss_bytes": rss, "results": results}, indent=2) + "\n")


if __name__ == "__main__":
    main()
