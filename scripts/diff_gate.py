#!/usr/bin/env python3
"""Incomplete L1 differential gate against the pinned Go S2 module.

Creates a temporary MoonBit test file; it is removed on exit and excluded from
the package by .moonignore. All inputs and outputs are counted. The command
fails closed until remaining L1 opcode and boundary coverage is implemented.
"""
import argparse
import json
import os
from pathlib import Path
import random
import re
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ORACLE = ROOT / "tools" / "s2-oracle-go"
EXPECTED_SHA = "060cd74ed0c3091d6976a8b79cdc9b7313294aa4"
TARGETS = ("native", "js", "wasm-gc")
GENERATED = ROOT / "s2_diff_generated_test.mbt"

def command(args, cwd):
    p = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT)
    if p.returncode:
        raise RuntimeError(f"{args!r} exited {p.returncode}:\n{p.stdout}")
    return p.stdout

def fhex(v):
    return struct.pack(">d", v).hex()

def exchange(binary, requests):
    payload = "".join(json.dumps(r, separators=(",", ":")) + "\n" for r in requests)
    p = subprocess.run([str(binary)], input=payload, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, cwd=ORACLE)
    if p.returncode:
        raise RuntimeError(f"oracle exit {p.returncode}: {p.stderr}")
    rows = [json.loads(line) for line in p.stdout.splitlines()]
    if len(rows) != len(requests) or not rows:
        raise RuntimeError(f"oracle output count {len(rows)} != input count {len(requests)}")
    for i, (req, row) in enumerate(zip(requests, rows)):
        if row.get("id") != req["id"] or row.get("op") != req["op"] or not row.get("ok"):
            raise RuntimeError(f"oracle response mismatch at {i}: {row}")
    return rows

def hx(s):
    if not re.fullmatch("[0-9a-f]{16}", s):
        raise RuntimeError(f"bad 64-bit hex: {s!r}")
    return "0x" + s + "UL"

def emit_case(n, lat, lng, level, leaf, parent, info, neighbors):
    b = []
    def add(s): b.append("  " + s)
    b.append(f'///|\ntest "s2diff_{n:04d}" {{')
    add(f'let ll = match @s2geo.LatLng::from_degrees({hx(fhex(lat))}.reinterpret_as_double(), {hx(fhex(lng))}.reinterpret_as_double()) {{ Ok(x) => x; Err(_) => abort("lat lng") }}')
    add("let leaf = @s2geo.CellId::from_lat_lng(ll)")
    add(f'assert_eq(leaf.raw(), {hx(leaf["cell_id_hex"])})')
    add(f'assert_eq(leaf.to_token(), "{leaf["token"]}")')
    add(f'let cell = match leaf.parent({level}) {{ Ok(x) => x; Err(_) => abort("parent") }}')
    add(f'assert_eq(cell.raw(), {hx(parent["cell_id_hex"])})')
    add(f'assert_eq(cell.face(), {info["face"]})')
    add(f'assert_eq(cell.level(), {info["level"]})')
    add(f'assert_eq(cell.range_min(), {hx(info["range_min_hex"])})')
    add(f'assert_eq(cell.range_max(), {hx(info["range_max_hex"])})')
    add(f'assert_eq(cell.to_token(), "{info["token"]}")')
    add(f'assert_eq(@s2geo.CellId::from_token("{info["token"]}"), Ok(cell))')
    add("assert_true(cell.contains(leaf))")
    add("assert_true(cell.intersects(leaf))")
    if level == 30:
        add("assert_true(cell.children() is Err(_))")
    else:
        add('let children = match cell.children() { Ok(x) => x; Err(_) => abort("children") }')
        if len(info.get("children_hex", [])) != 4: raise RuntimeError("oracle children count")
        for k, h in enumerate(info["children_hex"]): add(f'assert_eq(children[{k}].raw(), {hx(h)})')
    add("let edges = cell.edge_neighbors()")
    if len(info["edge_neighbors_hex"]) != 4 or len(neighbors["neighbors_hex"]) != 8: raise RuntimeError("oracle neighbor count")
    for k, h in enumerate(info["edge_neighbors_hex"]): add(f'assert_eq(edges[{k}].raw(), {hx(h)})')
    add(f'let all = match cell.all_neighbors({level}, 8) {{ Ok(x) => x; Err(_) => abort("all neighbors") }}')
    add("assert_eq(all.length(), 8)")
    for k, h in enumerate(neighbors["neighbors_hex"]): add(f'assert_eq(all[{k}].raw(), {hx(h)})')
    add("let center = leaf.to_lat_lng()")
    add(f'assert_true((center.lat_degrees() - {hx(leaf["lat_f64_hex"])}.reinterpret_as_double()).abs() <= 0.000000000003)')
    add(f'assert_true((center.lng_degrees() - {hx(leaf["lng_f64_hex"])}.reinterpret_as_double()).abs() <= 0.000000000003)')
    b.append("}")
    return "\n".join(b)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tier", required=True, choices=["L1"])
    parser.add_argument("--seed", required=True, type=int)
    parser.add_argument("--targets", required=True)
    args = parser.parse_args()
    targets = args.targets.split(",")
    if len(targets) != len(TARGETS) or set(targets) != set(TARGETS):
        raise RuntimeError("L1 requires native,js,wasm-gc exactly once")
    if GENERATED.exists():
        raise RuntimeError(f"refusing to overwrite {GENERATED.name}")
    module = json.loads(command(["go", "mod", "download", "-json", "github.com/golang/geo"], ORACLE))
    metadata = json.loads(Path(module["Info"]).read_text())
    actual = metadata.get("Origin", {}).get("Hash")
    if actual != EXPECTED_SHA:
        raise RuntimeError(f"upstream hash mismatch: {actual!r}")
    command(["go", "mod", "verify"], ORACLE)
    rng = random.Random(args.seed)
    points = [(0.0, 0.0), (90.0, 0.0), (-90.0, 0.0),
              (0.0, 180.0), (0.0, -180.0),
              (35.264389682754654, 45.0), (37.7749, -122.4194)]
    points += [(rng.uniform(-89.999, 89.999), rng.uniform(-179.999, 179.999))
               for _ in range(1000 - len(points))]
    levels = [0, 30, 1, 29, 0, 30, 15] + [rng.randrange(31) for _ in points[7:]]
    with tempfile.TemporaryDirectory(prefix="s2diff-", dir=os.environ["TMPDIR"]) as tmp:
        binary = Path(tmp) / "oracle"
        command(["go", "build", "-o", str(binary), "."], ORACLE)
        req = [{"id": str(i), "op": "latlng_to_cellid", "lat_f64_hex": fhex(a),
                "lng_f64_hex": fhex(b), "level": 30} for i, (a, b) in enumerate(points)]
        leaves = exchange(binary, req)
        parents = exchange(binary, [{"id": str(i), "op": "parent", "cell_id_hex": r["cell_id_hex"],
                                      "level": levels[i]} for i, r in enumerate(leaves)])
        infos = exchange(binary, [{"id": str(i), "op": "cell_info", "cell_id_hex": r["cell_id_hex"]}
                                  for i, r in enumerate(parents)])
        neighbors = exchange(binary, [{"id": str(i), "op": "all_neighbors", "cell_id_hex": r["cell_id_hex"],
                                       "level": levels[i], "max_output": 8} for i, r in enumerate(parents)])
        print(f"seed={args.seed} upstream={actual} cases={len(points)} oracle_requests={len(points)*4}", flush=True)
        print("opcodes=latlng_to_cellid,parent,cell_info,all_neighbors; comparisons include token, range, children, edge neighbors, center and positive relations", flush=True)
        source = "\n\n".join(emit_case(i, a, b, levels[i], leaves[i], parents[i], infos[i], neighbors[i])
                                for i, (a, b) in enumerate(points)) + "\n"
        try:
            GENERATED.write_text(source)
            failures = []
            for target in targets:
                run = subprocess.run(["moon", "test", "--target", target, "--filter", "s2diff_*"], cwd=ROOT,
                                     text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                output = run.stdout
                match = re.search(r"Total tests:\s*(\d+), passed:\s*(\d+), failed:\s*(\d+)", output)
                if run.returncode or not match or tuple(map(int, match.groups())) != (len(points), len(points), 0):
                    failures.append(target)
                    print(f"{target}: exit={run.returncode}\n{output}", flush=True)
                else:
                    print(f"{target}: {len(points)}/{len(points)} passed", flush=True)
            if failures:
                raise RuntimeError("target failures: " + ",".join(failures))
        finally:
            GENERATED.unlink(missing_ok=True)
    raise RuntimeError("L1 coverage incomplete: negative relations, independent IJ/point conversions, traversal, and broader seam cases are not yet tested")

if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError) as error:
        print(f"L1 FAILED: {error}", file=sys.stderr)
        sys.exit(1)
