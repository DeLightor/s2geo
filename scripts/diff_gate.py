#!/usr/bin/env python3
"""L1 differential gate against the pinned Go S2 module.

Generated MoonBit test fixtures are excluded from packages and removed on exit.
Each oracle response and every backend's actual test count is checked.
"""
import argparse
import json
import math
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
L2_REQUIRED_OPS = frozenset({"cell_geometry", "cell_union", "cap_geometry", "rect_geometry"})

def require_l2_coverage(covered):
    missing = L2_REQUIRED_OPS - set(covered)
    if missing:
        raise RuntimeError("L2 missing required opcode coverage: " + ",".join(sorted(missing)))

def command(args, cwd):
    p = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT)
    if p.returncode:
        raise RuntimeError(f"{args!r} exited {p.returncode}:\n{p.stdout}")
    return p.stdout

def valid_test_summary(exit_code, output, expected):
    match = re.search(r"Total tests:\s*(\d+), passed:\s*(\d+), failed:\s*(\d+)", output)
    return (expected > 0 and exit_code == 0 and match is not None and
            tuple(map(int, match.groups())) == (expected, expected, 0))

def fhex(v):
    return struct.pack(">d", v).hex()

def exchange(binary, requests, allow_errors=False):
    payload = "".join(json.dumps(r, separators=(",", ":")) + "\n" for r in requests)
    p = subprocess.run([str(binary)], input=payload, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, cwd=ORACLE)
    if p.returncode:
        raise RuntimeError(f"oracle exit {p.returncode}: {p.stderr}")
    rows = [json.loads(line) for line in p.stdout.splitlines()]
    if len(rows) != len(requests) or not rows:
        raise RuntimeError(f"oracle output count {len(rows)} != input count {len(requests)}")
    for i, (req, row) in enumerate(zip(requests, rows)):
        if row.get("id") != req["id"] or row.get("op") != req["op"] or (not allow_errors and not row.get("ok")):
            raise RuntimeError(f"oracle response mismatch at {i}: {row}")
    return rows

def hx(s):
    if not re.fullmatch("[0-9a-f]{16}", s):
        raise RuntimeError(f"bad 64-bit hex: {s!r}")
    return "0x" + s + "UL"

def reference_unstable_points(binary, points, leaves, level=30):
    """返回「参考实现在输入 ±1 ULP 内就会改变答案」的点下标。

    这类点正好压在地理格子边界上（立方体面角、极值点）：同一份 pinned Go 参考
    在不同 CPU 架构的 trig/FMA 实现下就会给出相邻的两个叶子格，所以它们不能作为
    逐位相等的判据。判据由参考实现自身给出，不写死任何格子 ID，因此在任何架构
    上含义一致。
    """
    perturbations = []
    for i, (lat, lng) in enumerate(points):
        for plat, plng in ((math.nextafter(lat, math.inf), lng), (math.nextafter(lat, -math.inf), lng),
                           (lat, math.nextafter(lng, math.inf)), (lat, math.nextafter(lng, -math.inf))):
            perturbations.append({"id": f"{i}:{len(perturbations)}", "op": "latlng_to_cellid",
                                  "lat_f64_hex": fhex(plat), "lng_f64_hex": fhex(plng), "level": level})
    rows = exchange(binary, perturbations, allow_errors=True)
    unstable = set()
    for row in rows:
        if not row.get("ok"):
            continue
        i = int(row["id"].split(":")[0])
        if row.get("cell_id_hex") != leaves[i]["cell_id_hex"]:
            unstable.add(i)
    return sorted(unstable)

def emit_case(n, lat, lng, level, leaf, parent, info, neighbors, relation, previous, following, face_pos, ij_req, ij, pt_req, point, token_result, allowed_leaves=None):
    b = []
    def add(s): b.append("  " + s)
    b.append(f'///|\ntest "s2diff_{n:04d}" {{')
    add(f'let ll = match @s2geo.LatLng::from_degrees({hx(fhex(lat))}.reinterpret_as_double(), {hx(fhex(lng))}.reinterpret_as_double()) {{ Ok(x) => x; Err(_) => abort("lat lng") }}')
    add("let leaf = @s2geo.CellId::from_lat_lng(ll)")
    # 与 leaf 无关的三组断言（face/pos/level 编码、面内 ij 编码、点向量）
    independent = []
    def add_ind(s): independent.append("  " + s)
    add_ind(f'let face_pos = match @s2geo.CellId::from_face_pos_level({face_pos["face_input"]}, {hx(face_pos["pos_input"])}, {face_pos["level_input"]}) {{ Ok(x) => x; Err(_) => abort("face pos") }}')
    add_ind(f'assert_eq(face_pos.raw(), {hx(face_pos["cell_id_hex"])})')
    add_ind(f'let ij = match @s2geo.CellId::from_face_ij({ij_req["face"]}, {ij_req["i"]}, {ij_req["j"]}) {{ Ok(x) => x; Err(_) => abort("ij") }}')
    add_ind(f'assert_eq(ij.raw(), {hx(ij["cell_id_hex"])})')
    add_ind(f'let p = match @s2geo.Point3::new({hx(pt_req["x_f64_hex"])}.reinterpret_as_double(), {hx(pt_req["y_f64_hex"])}.reinterpret_as_double(), {hx(pt_req["z_f64_hex"])}.reinterpret_as_double()) {{ Ok(x) => x; Err(_) => abort("point") }}')
    add_ind(f'assert_eq(@s2geo.CellId::from_point(p).raw(), {hx(point["cell_id_hex"])})')
    if allowed_leaves:
        # 该输入点在一个 ULP 内就能让参考实现自己换答案（立方体面角/极值边界），
        # 因此只要求落在参考实现给出的叶子格及其 level-30 邻居集合内；
        # 其余由 leaf 派生的量按定义会随之变化，不再逐个断言。
        cond = " || ".join(f'leaf.raw() == {hx(h)}' for h in sorted(allowed_leaves))
        add(f'assert_true({cond})')
        b.extend(independent)
        b.append("}")
        return "\n".join(b)
    add(f'assert_eq(leaf.raw(), {hx(leaf["cell_id_hex"])})')
    add(f'assert_eq(leaf.to_token(), "{leaf["token"]}")')
    add(f'let cell = match leaf.parent({level}) {{ Ok(x) => x; Err(_) => abort("parent") }}')
    add(f'assert_eq(cell.raw(), {hx(parent["cell_id_hex"])})')
    add(f'assert_eq(cell.face(), {info["face"]})')
    add(f'assert_eq(cell.level(), {info["level"]})')
    add(f'assert_eq(cell.position(), {hx(format(int(info["cell_id_hex"],16) & ((1<<61)-1), "016x"))})')
    add(f'assert_eq(cell.is_leaf(), {str(level == 30).lower()})')
    add(f'assert_eq(cell.is_face(), {str(level == 0).lower()})')
    add(f'assert_eq(cell.range_min(), {hx(info["range_min_hex"])})')
    add(f'assert_eq(cell.range_max(), {hx(info["range_max_hex"])})')
    add(f'assert_eq(cell.to_token(), "{info["token"]}")')
    add(f'assert_eq(@s2geo.CellId::from_token("{info["token"]}"), Ok(cell))')
    add("assert_true(cell.contains(leaf))")
    add("assert_true(cell.intersects(leaf))")
    other = relation["other"]
    add(f'let other = match @s2geo.CellId::from_raw({hx(other)}) {{ Ok(x) => x; Err(_) => abort("other") }}')
    add(f'assert_eq(cell.contains(other), {str(relation["contains"]).lower()})')
    add(f'assert_eq(cell.intersects(other), {str(relation["intersects"]).lower()})')
    for name, row in (("next", following), ("prev", previous)):
        if row.get("ok"):
            add(f'let adjacent = match cell.{name}() {{ Ok(x) => x; Err(_) => abort("{name}") }}')
            add(f'assert_eq(adjacent.raw(), {hx(row["cell_id_hex"])})')
        elif row.get("error") == "invalid_cell_id":
            add(f'assert_true(cell.{name}() is Err(_))')
        else:
            raise RuntimeError(f"unexpected {name} error: {row}")
    b.extend(independent)
    add(f'assert_eq(@s2geo.CellId::from_token("{info["token"]}").map(fn(x) {{ x.raw() }}), Ok({hx(token_result["cell_id_hex"])}))')
    if level == 30:
        add("assert_true(cell.children() is Err(_))")
    else:
        add('let children = match cell.children() { Ok(x) => x; Err(_) => abort("children") }')
        if len(info.get("children_hex", [])) != 4: raise RuntimeError("oracle children count")
        add(f'let descendants = match cell.descendants({level + 1}, 4) {{ Ok(x) => x; Err(_) => abort("descendants") }}')
        for k, h in enumerate(info["children_hex"]):
            add(f'assert_eq(children[{k}].raw(), {hx(h)})')
            add(f'assert_eq(cell.child({k}).map(fn(x) {{ x.raw() }}), Ok({hx(h)}))')
            add(f'assert_eq(descendants[{k}].raw(), {hx(h)})')
    add("let edges = cell.edge_neighbors()")
    expected_neighbors = (4 << (neighbors["query_level"] - level)) + 4
    if len(info["edge_neighbors_hex"]) != 4 or len(neighbors["neighbors_hex"]) != expected_neighbors:
        raise RuntimeError("oracle neighbor count")
    for k, h in enumerate(info["edge_neighbors_hex"]): add(f'assert_eq(edges[{k}].raw(), {hx(h)})')
    add(f'let all = match cell.all_neighbors({neighbors["query_level"]}, {expected_neighbors}) {{ Ok(x) => x; Err(_) => abort("all neighbors") }}')
    add(f"assert_eq(all.length(), {expected_neighbors})")
    for k, h in enumerate(neighbors["neighbors_hex"]): add(f'assert_eq(all[{k}].raw(), {hx(h)})')
    add("let point_center = cell.to_point()")
    for axis in ("x", "y", "z"):
        add(f'assert_true((point_center.{axis}() - {hx(info[axis+"_f64_hex"])}.reinterpret_as_double()).abs() <= 0.000000000000002)')
    add("let center = leaf.to_lat_lng()")
    add(f'assert_true((center.lat_degrees() - {hx(leaf["lat_f64_hex"])}.reinterpret_as_double()).abs() <= 0.000000000003)')
    add(f'assert_true((center.lng_degrees() - {hx(leaf["lng_f64_hex"])}.reinterpret_as_double()).abs() <= 0.000000000003)')
    b.append("}")
    return "\n".join(b)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tier", required=True, choices=["L1", "L2", "L3"])
    parser.add_argument("--seed", required=True, type=int)
    parser.add_argument("--targets", required=True)
    args = parser.parse_args()
    targets = args.targets.split(",")
    if len(targets) != len(TARGETS) or set(targets) != set(TARGETS):
        raise RuntimeError("L1 requires native,js,wasm-gc exactly once")
    if GENERATED.exists():
        raise RuntimeError(f"refusing to overwrite {GENERATED.name}")
    if args.tier == "L2":
        from diff_l2 import run_l2
        run_l2(args.seed, targets)
        return
    if args.tier == "L3":
        from diff_l3 import run_l3
        run_l3(args.seed, targets)
        return
    print(command([sys.executable, "-B", str(ROOT / "scripts/test_diff_gate.py")], ROOT), end="", flush=True)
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
    for lat in (-35.264389682754654, 35.264389682754654):
        for lng in (-135.0, -45.0, 45.0, 135.0):
            for a in (math.nextafter(lat, -math.inf), lat, math.nextafter(lat, math.inf)):
                for b in (math.nextafter(lng, -math.inf), lng, math.nextafter(lng, math.inf)):
                    points.append((a, b))
    points += [(0.0, math.nextafter(180.0, 0.0)), (0.0, math.nextafter(-180.0, 0.0)),
               (math.nextafter(90.0, 0.0), 0.0), (math.nextafter(-90.0, 0.0), 0.0)]
    points += [(rng.uniform(-89.999, 89.999), rng.uniform(-179.999, 179.999))
               for _ in range(1000 - len(points))]
    levels = [0, 30, 1, 29, 0, 30, 15] + [rng.randrange(31) for _ in points[7:]]
    with tempfile.TemporaryDirectory(prefix="s2diff-", dir=os.environ.get("TMPDIR")) as tmp:
        binary = Path(tmp) / "oracle"
        command(["go", "build", "-o", str(binary), "."], ORACLE)
        req = [{"id": str(i), "op": "latlng_to_cellid", "lat_f64_hex": fhex(a),
                "lng_f64_hex": fhex(b), "level": 30} for i, (a, b) in enumerate(points)]
        leaves = exchange(binary, req)
        parents = exchange(binary, [{"id": str(i), "op": "parent", "cell_id_hex": r["cell_id_hex"],
                                      "level": levels[i]} for i, r in enumerate(leaves)])
        infos = exchange(binary, [{"id": str(i), "op": "cell_info", "cell_id_hex": r["cell_id_hex"]}
                                  for i, r in enumerate(parents)])
        neighbor_levels = [min(level + i % 3, 30) for i, level in enumerate(levels)]
        neighbors = exchange(binary, [{"id": str(i), "op": "all_neighbors", "cell_id_hex": r["cell_id_hex"],
                                       "level": neighbor_levels[i], "max_output": 20} for i, r in enumerate(parents)])
        for i, row in enumerate(neighbors): row["query_level"] = neighbor_levels[i]
        tokens = exchange(binary, [{"id": str(i), "op":"token_to_cellid", "token":r["token"]} for i,r in enumerate(infos)])
        relations = exchange(binary, [{"id":str(i), "op":"relation", "cell_id_hex":r["cell_id_hex"],
                                       "other_id_hex":leaves[(i+113)%len(points)]["cell_id_hex"]} for i,r in enumerate(parents)])
        for i, row in enumerate(relations): row["other"] = leaves[(i+113)%len(points)]["cell_id_hex"]
        previous = exchange(binary, [{"id":str(i), "op":"prev", "cell_id_hex":r["cell_id_hex"]} for i,r in enumerate(parents)], allow_errors=True)
        following = exchange(binary, [{"id":str(i), "op":"next", "cell_id_hex":r["cell_id_hex"]} for i,r in enumerate(parents)], allow_errors=True)
        fp_req = [{"id":str(i), "op":"face_pos_level", "face":rng.randrange(6), "pos_hex":format(rng.getrandbits(61),"016x"), "level":rng.randrange(31)} for i in range(len(points))]
        fps = exchange(binary, fp_req)
        for row, req in zip(fps,fp_req): row.update(face_input=req["face"],pos_input=req["pos_hex"],level_input=req["level"])
        ij_req = [{"id":str(i), "op":"face_ij", "face":i%6, "i":rng.randrange(1<<30), "j":rng.randrange(1<<30)} for i in range(len(points))]
        for i in range(24):
            ij_req[i].update(face=i//4, i=(0 if i%2==0 else (1<<30)-1),
                             j=(0 if i%4<2 else (1<<30)-1))
        ijs = exchange(binary, ij_req)
        pt_req = [{"id":str(i), "op":"point_to_cellid", "x_f64_hex":fhex(rng.uniform(-1,1)),
                   "y_f64_hex":fhex(rng.uniform(-1,1)), "z_f64_hex":fhex(rng.uniform(-1,1))} for i in range(len(points))]
        point_boundaries = [(x,y,z) for x in (-1.0,1.0) for y in (-1.0,1.0) for z in (-1.0,1.0)]
        point_boundaries += [(1.0,0.0,0.0),(-1.0,0.0,0.0),(0.0,1.0,0.0),
                             (0.0,-1.0,0.0),(0.0,0.0,1.0),(0.0,0.0,-1.0)]
        for i, (x,y,z) in enumerate(point_boundaries):
            pt_req[i].update(x_f64_hex=fhex(x), y_f64_hex=fhex(y), z_f64_hex=fhex(z))
        pts = exchange(binary, pt_req)
        invalid = [
          ({"op":"cell_info", "cell_id_hex":"0000000000000000"}, "invalid_cell_id_hex", '@s2geo.CellId::from_raw(0UL) is Err(@s2geo.S2Error::InvalidCellId)'),
          ({"op":"face_pos_level","face":6,"pos_hex":"0000000000000000","level":0}, "invalid_face", '@s2geo.CellId::from_face(6) is Err(@s2geo.S2Error::InvalidFace)'),
          ({"op":"face_pos_level","face":0,"pos_hex":"0000000000000000","level":31}, "invalid_level", '@s2geo.CellId::from_face_pos_level(0,0UL,31) is Err(@s2geo.S2Error::InvalidLevel)'),
          ({"op":"face_pos_level","face":0,"pos_hex":"2000000000000000","level":0}, "invalid_position", '@s2geo.CellId::from_face_pos_level(0,0x2000000000000000UL,0) is Err(@s2geo.S2Error::InvalidPosition)'),
          ({"op":"face_ij","face":0,"i":-1,"j":0}, "invalid_ij", '@s2geo.CellId::from_face_ij(0,-1,0) is Err(@s2geo.S2Error::InvalidIJ)'),
          ({"op":"token_to_cellid","token":"X"}, "invalid_token", '@s2geo.CellId::from_token("X") is Err(@s2geo.S2Error::InvalidToken)'),
          ({"op":"point_to_cellid","x_f64_hex":"0000000000000000","y_f64_hex":"0000000000000000","z_f64_hex":"0000000000000000"}, "zero_vector", '@s2geo.Point3::new(0.0,0.0,0.0) is Err(@s2geo.S2Error::ZeroVector)'),
          ({"op":"point_to_cellid","x_f64_hex":"7ff8000000000000","y_f64_hex":"0000000000000000","z_f64_hex":"0000000000000000"}, "non_finite_coordinate", '@s2geo.Point3::new(0x7ff8000000000000UL.reinterpret_as_double(),0.0,0.0) is Err(@s2geo.S2Error::NonFinite)'),
          ({"op":"latlng_to_cellid","lat_f64_hex":"7ff0000000000000","lng_f64_hex":"0000000000000000","level":30}, "non_finite_coordinate", '@s2geo.LatLng::from_degrees(0x7ff0000000000000UL.reinterpret_as_double(),0.0) is Err(@s2geo.S2Error::NonFinite)'),
          ({"op":"latlng_to_cellid","lat_f64_hex":fhex(91.0),"lng_f64_hex":"0000000000000000","level":30}, "coordinate_out_of_range", '@s2geo.LatLng::from_degrees(91.0,0.0) is Err(@s2geo.S2Error::LatitudeOutOfRange)'),
          ({"op":"latlng_to_cellid","lat_f64_hex":"0000000000000000","lng_f64_hex":fhex(181.0),"level":30}, "coordinate_out_of_range", '@s2geo.LatLng::from_degrees(0.0,181.0) is Err(@s2geo.S2Error::LongitudeOutOfRange)'),
          ({"op":"all_neighbors","cell_id_hex":"1000000000000000","level":2,"max_output":3}, "resource_limit", '@s2geo.CellId::from_face(0).unwrap().all_neighbors(2,3) is Err(@s2geo.S2Error::ResourceLimit)'),
        ]
        invalid_requests = [dict(req, id="invalid"+str(i)) for i,(req,_,_) in enumerate(invalid)]
        invalid_rows = exchange(binary, invalid_requests, allow_errors=True)
        for row, (_, expected, _) in zip(invalid_rows,invalid):
            if row.get("ok") or row.get("error") != expected:
                raise RuntimeError(f"invalid request accepted or wrong error: {row}")
        invalid_source = '///|\ntest "s2diff_invalid_inputs" {\n' + "\n".join('  assert_true(' + x[2] + ')' for x in invalid) + '\n}\n'
        print(f"seed={args.seed} upstream={actual} cases={len(points)} invalid={len(invalid)} oracle_requests={len(points)*15+len(invalid)}", flush=True)
        print("opcodes=latlng_to_cellid,parent,cell_info,all_neighbors,token_to_cellid,relation,prev,next,face_pos_level,face_ij,point_to_cellid", flush=True)
        unstable = reference_unstable_points(binary, points, leaves)
        allowed = {}
        if unstable:
            bounds = exchange(binary, [{"id": str(i), "op": "all_neighbors",
                                        "cell_id_hex": leaves[i]["cell_id_hex"],
                                        "level": 30, "max_output": 20} for i in unstable])
            for i, row in zip(unstable, bounds):
                allowed[i] = set(row.get("neighbors_hex") or []) | {leaves[i]["cell_id_hex"]}
        print(f"boundary_sensitive={len(unstable)} (reference answer changes within 1 ULP; "
              f"checked as leaf-neighbour membership instead of exact equality): {unstable}", flush=True)
        source = "\n\n".join(emit_case(i, a, b, levels[i], leaves[i], parents[i], infos[i], neighbors[i], relations[i], previous[i], following[i], fps[i], ij_req[i], ijs[i], pt_req[i], pts[i], tokens[i], allowed.get(i))
                                for i, (a, b) in enumerate(points)) + "\n" + invalid_source
        try:
            GENERATED.write_text(source)
            failures = []
            for target in targets:
                run = subprocess.run(["moon", "test", "--target", target, "--filter", "s2diff_*"], cwd=ROOT,
                                     text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                output = run.stdout
                if not valid_test_summary(run.returncode, output, len(points) + 1):
                    failures.append(target)
                    print(f"{target}: exit={run.returncode}\n{output}", flush=True)
                else:
                    print(f"{target}: {len(points)}/{len(points)} vectors plus invalid-input test passed", flush=True)
            if failures:
                raise RuntimeError("target failures: " + ",".join(failures))
        finally:
            GENERATED.unlink(missing_ok=True)
    print("L1 passed: all requested backends, vector counts and invalid-input tests", flush=True)

if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError) as error:
        print(f"Differential gate FAILED: {error}", file=sys.stderr)
        sys.exit(1)
